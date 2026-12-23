#!/usr/bin/env sh
#/ Usage: tomdoc.sh [options] [--] [<shell-script>...]
#/
#/     -h, --help               show help text
#/     --version                show version
#/     -t, --text               produce plain text (default format)
#/     -m, --markdown           produce markdown
#/     -a, --access <level>     filter by access level
#/
#/ Parse TomDoc'd shell scripts and generate pretty documentation from it.
#
# Written by Mathias Lafeldt <mathias.lafeldt@gmail.com>, later project was
# transfered to Tyler Akins <fidian@rumkin.com>.

set -e
test -n "$TOMDOCSH_DEBUG" && set -x

# Current version of tomdoc.sh.
TOMDOCSH_VERSION="0.1.11"

generate=generate_text
access=

while test "$#" -ne 0; do
    case "$1" in
    -h | --h | --he | --hel | --help)
        grep '^#/' <"$0" | cut -c4-
        exit 0
        ;;
    --version)
        printf "tomdoc.sh version %s\n" "$TOMDOCSH_VERSION"
        exit 0
        ;;
    -t | --t | --te | --tex | --text)
        generate=generate_text
        shift
        ;;
    -m | --m | --ma | --mar | --mark | --markd | --markdo | --markdow | --markdown)
        generate=generate_markdown
        shift
        ;;
    -a | --a | --ac | --acc | --acce | --acces | --access)
        test "$#" -ge 2 || {
            printf "error: %s requires an argument\n" "$1" >&2
            exit 1
        }
        access="$2"
        shift 2
        ;;
    --)
        shift
        break
        ;;
    '' | - | [!-]*)
        break
        ;;
    -*)
        printf "error: invalid option '%s'\n" "$1" >&2
        exit 1
        ;;
    esac
done

# Regular expression matching at least one whitespace.
SPACE_RE='[[:space:]][[:space:]]*'

# Regular expression matching optional whitespace.
OPTIONAL_SPACE_RE='[[:space:]]*'

# The inverse of the above, must match at least one character
NOT_SPACE_RE='[^[:space:]][^[:space:]]*'

# Regular expression matching shell function or variable name.  Functions may
# use nearly every character.  See [issue #8].  Disallowed characters (hex,
# octal, then a description or a character):
#
#   00 000 null       01 001 SOH        09 011 Tab        0a 012 Newline
#   20 040 Space      22 042 Quote      23 043 #          24 044 $
#   26 046 &          27 047 Apostrophe 28 050 (          29 051 )
#   2d 055 Hyphen     3b 073 ;          3c 074 <          3d 075 =
#   3e 076 >          5b 133 [          5c 134 Backslash  60 140 Backtick
#   7c 174 |          7f 177 Delete
#
# Exceptions allowed as leading character:  \x3d and \x5b
# Exceptions allowed as secondary character: \x23 and \x2d
#
# Must translate to raw characters because Mac OS X's sed does not work with
# escape sequences.  All escapes are handled by printf.
#
# Must use a hyphen first because otherwise it is an invalid range expression.
#
# [issue #8]: https://github.com/tests-always-included/tomdoc.sh/issues/8
FUNC_NAME_RE=$(printf "[^-\\001\\011 \"#$&'();<>\\134\\140|\\177][^\\001\\011 \"$&'();<=>[\\134\\140|\\177]*")

# Regular expression matching variable names.  Similar to FUNC_NAME_RE.
# Variables are far more restrictive.
#
# Leading characters can be A-Z, _, a-z.
# Secondary characters can be 0-9, A-Z, _, a-z
VAR_NAME_RE='[A-Z_a-z][0-9A-Z_a-z]*'

# Regular expression matching any number of flags, as used by `declare`.
FLAGS_RE="\(-[-a-zA-Z]*$SPACE_RE\)*"

# A carriage return, removed from the end of lines in files with CRLF.
CR=$(printf '\r')

# Strip leading whitespace and '#' from TomDoc strings.
#
# Can not use \?, use \{0,1\} instead to preserve Mac support.
#
# Returns nothing.
uncomment() {
    sed -e "s/^$OPTIONAL_SPACE_RE#[[:space:]]\{0,1\}//"
}

# Generate the documentation for a shell function or variable in plain text
# format and write it to stdout.
#
# $1 - Function or variable name
# $2 - TomDoc string
#
# Returns nothing.
generate_text() {
    cat <<EOF
--------------------------------------------------------------------------------
$1

$(printf "%s" "$2" | uncomment)

EOF
}

# Generate the documentation for a shell function or variable in markdown format
# and write it to stdout.
#
# $1 - Function or variable name
# $2 - TomDoc string
#
# Returns nothing.
generate_markdown() {
    printf "%s\n" '`'"$1"'`'
    printf "%s" " $1 " | tr -c - -
    printf "\n\n"

    last=""
    did_newline=false
    last_was_option=false

    # Everything that needs a regular expression is done by a single sed because
    # running commands for every line is slow.  It adds one character to the
    # beginning of each line:
    #
    #   +       An argument
    #   >       An indented argument, indentation is removed
    #   (space) Any other line
    printf "%s\n" "$2" | uncomment | sed \
        -e "s/$SPACE_RE$//" \
        -e "s/^/ /" \
        -e "s/^ \($NOT_SPACE_RE$SPACE_RE-$SPACE_RE\)/+\1/" \
        -e "s/^ $SPACE_RE\($NOT_SPACE_RE$SPACE_RE-$SPACE_RE\)/>\1/" | while IFS='' read -r line; do
        type="${line%"${line#?}"}"
        line="${line#?}"

        if test "$type" != " "; then
            # This is for arguments
            if ! $did_newline; then
                printf "\n"
            fi

            if test "$type" = "+"; then
                printf "%s" "* $line"
            else
                printf "%s" "    * $line"
            fi

            last_was_option=true

            # shellcheck disable=SC2030

            did_newline=false
        else
            case "$line" in
            "")
                # Check for end of paragraph / section
                if ! $did_newline; then
                    printf "\n"
                fi

                printf "\n"
                did_newline=true
                last_was_option=false
                ;;

            "  "*)
                # Examples and option continuation
                if $last_was_option; then
                    printf " %s" "${line#"${line%%[! ]*}"}"
                    did_newline=false
                else
                    printf "  %s\n" "$line"
                    did_newline=true
                fi
                ;;

            "* "*)
                # A list should not continue a previous paragraph.
                printf "%s\n" "$line"
                did_newline=true
                ;;

            *)
                # Paragraph text (does not start with a space)
                case "$last" in
                "")
                    # Start a new paragraph - no space at the beginning
                    printf "%s" "$line"
                    ;;

                *)
                    # Continue this line - include space at the beginning
                    printf " %s" "$line"
                    ;;
                esac

                did_newline=false
                last_was_option=false
                ;;
            esac
        fi

        last="$line"
    done

    # shellcheck disable=SC2031

    if ! $did_newline; then
        printf "\n"
    fi
}

# Read lines from stdin, look for shell function or variable definition, and
# print function or variable name if found; otherwise, print nothing.
#
# Can not use \?, use \{0,1\} instead to preserve Mac support.
# Can not use \(a\|b\), use two patterns instead for Mac support.
#
# Returns nothing.
parse_code() {
    sed -n \
        -e "s/^$OPTIONAL_SPACE_RE\(function$SPACE_RE\)\{0,1\}\($FUNC_NAME_RE\)$OPTIONAL_SPACE_RE().*$/\2()/p" \
        -e "s/^${OPTIONAL_SPACE_RE}function$SPACE_RE\($FUNC_NAME_RE\)$OPTIONAL_SPACE_RE$/\1()/p" \
        -e "s/^${OPTIONAL_SPACE_RE}function$SPACE_RE\($FUNC_NAME_RE\)${SPACE_RE}[{(#].*$/\1()/p" \
        -e "s/^$OPTIONAL_SPACE_RE\(export$SPACE_RE\)\{0,1\}\($VAR_NAME_RE\)=.*$/\2/p" \
        -e "s/^${OPTIONAL_SPACE_RE}export$SPACE_RE\($VAR_NAME_RE\).*$/\1/p" \
        -e "s/^$OPTIONAL_SPACE_RE:$SPACE_RE\${\($VAR_NAME_RE\):\{0,1\}=.*$/\1/p" \
        -e "s/^${OPTIONAL_SPACE_RE}declare$SPACE_RE$FLAGS_RE\($VAR_NAME_RE\).*$/\2/p" \
        -e "s/^${OPTIONAL_SPACE_RE}typeset$SPACE_RE$FLAGS_RE\($VAR_NAME_RE\).*$/\2/p" \
        -e "s/^${OPTIONAL_SPACE_RE}readonly$SPACE_RE$FLAGS_RE\($VAR_NAME_RE\).*$/\2/p"
}

# Read lines from stdin, look for TomDoc'd shell functions and variables, and
# pass them to a generator for formatting.
#
# Returns nothing.
parse_tomdoc() {
    doc=

    # The last line might not end in a newline.
    while read -r line || test -n "$line"; do
        line="${line%"$CR"}"

        case "$line" in
        '# shellcheck'*)
            continue
            ;;

        '#' | '# '*)
            doc="$doc$line
"
            ;;
        *)
            test -n "$line" && test -n "$doc" && {
                # Match access level if given.
                test -n "$access" &&
                    case "$doc" in
                    "# $access:"*) ;;

                    *)
                        doc=
                        continue
                        ;;
                    esac

                name="$(printf "%s" "$line" | parse_code)"
                test -n "$name" && "$generate" "$name" "$doc"
            }
            doc=
            ;;
        esac
    done
}

status=0
test "$#" -ne 0 || set -- -

for file in "$@"; do
    if test "$file" = "-"; then
        parse_tomdoc
    elif test -r "$file" && test ! -d "$file"; then
        parse_tomdoc <"$file"
    else
        printf "error: can not read file '%s'\n" "$file" >&2
        status=1
    fi
done

exit "$status"
