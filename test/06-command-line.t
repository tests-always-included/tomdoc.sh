#!/usr/bin/env sh
# vi: set ft=sh :

test_description="Files, exit codes and line endings"

. ./sharness.sh

cat >expect <<EOF
--------------------------------------------------------------------------------
func()

Line 1

Line 3

EOF

test_expect_success "CRLF line endings" "
    printf '# Line 1\r\n#\r\n# Line 3\r\nfunc() {\r\n' >script &&
    tomdoc.sh script >result &&
    test_cmp expect result
"

test_expect_success "No newline at the end of the file" "
    printf '# Line 1\n#\n# Line 3\nfunc() { :; }' >script &&
    tomdoc.sh script >result &&
    test_cmp expect result
"

test_expect_success "Standard input" "
    tomdoc.sh <script >result &&
    test_cmp expect result &&
    tomdoc.sh - <script >result &&
    test_cmp expect result
"

test_expect_success "A file name starting with a hyphen" "
    cp script ./-script &&
    tomdoc.sh -- -script >result &&
    test_cmp expect result
"

test_expect_success "A missing file fails, others are still processed" "
    test_must_fail tomdoc.sh missing script >result 2>errors &&
    test_cmp expect result &&
    grep missing errors
"

test_expect_success "A directory fails" "
    mkdir directory &&
    test_must_fail tomdoc.sh directory
"

# Limited because this was an endless loop.
test_expect_success "An empty argument fails" "
    (ulimit -t 2 && test_must_fail tomdoc.sh '')
"

test_expect_success "Invalid options fail" "
    test_must_fail tomdoc.sh --invalid script &&
    test_must_fail tomdoc.sh --access
"

test_expect_success "Comments do not continue in the next file" "
    printf '# End of the first file\n' >first &&
    printf 'other() {\n' >second &&
    tomdoc.sh first second >result &&
    test_must_fail test -s result
"

cat >expect <<\EOF
`func()`
--------

Text with $HOME, `id`, \n, %s, & and \1. More text.

* $1 - Argument with \t, continued.
    * nested - Nested argument.

Examples

    func "$1" - \
      --option

* A list


EOF

cat >script <<\EOF
    # Text with $HOME, `id`, \n, %s, & and \1.
    # More text.
    #
    # $1 - Argument with \t,
    #      continued.
    #   nested - Nested argument.
    #
    # Examples
    #
    #   func "$1" - \
    #     --option
    #
    # * A list
    func() {
EOF

test_expect_success "Markdown with special characters" "
    tomdoc.sh --markdown script >result &&
    test_cmp expect result
"

test_expect_success "The version is installed without git tags" "
    cp '$SHARNESS_BUILD_DIRECTORY/Makefile' '$SHARNESS_BUILD_DIRECTORY/tomdoc.sh' . &&
    git init -q . &&
    make install bindir=installed &&
    installed/tomdoc.sh --version >result &&
    tomdoc.sh --version >expect &&
    test_cmp expect result
"

test_expect_success "The package files have the same version" "
    tomdoc.sh --version | sed 's/.* //' >expect &&
    sed -n 's/^version=//p' '$SHARNESS_BUILD_DIRECTORY/bpm.ini' >result &&
    test_cmp expect result &&
    sed -n 's/.*\"version\": \"\(.*\)\".*/\1/p' '$SHARNESS_BUILD_DIRECTORY/bpkg.json' >result &&
    test_cmp expect result
"

test_done
