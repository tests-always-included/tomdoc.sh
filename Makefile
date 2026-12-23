prefix ?= $(HOME)
bindir ?= $(prefix)/bin
SHFMT_FLAGS := -i 4 -ln posix
TESTS := $(wildcard test/*.t)

TOMDOCSH_VERSION := $(shell test -e .git && \
	git describe --tags --match "v[0-9]*" --abbrev=4 --dirty 2>/dev/null | cut -c2-)

# Without git or tags (like in a shallow clone), use the version in the script.
ifeq ($(TOMDOCSH_VERSION),)
TOMDOCSH_VERSION := $(shell sed -n -e "s/^TOMDOCSH_VERSION=\"\(.*\)\"/\1/p" tomdoc.sh)
endif

all:

lint: tomdoc.sh $(TESTS)
	shellcheck -x $^
	shfmt -d $(SHFMT_FLAGS) $^
	checkbashisms --posix $^

fmt: tomdoc.sh $(TESTS)
	shfmt -w $(SHFMT_FLAGS) $^

test: all
	$(MAKE) -C test

install: all
	mkdir -p '$(DESTDIR)$(bindir)'
	sed -e "s/\(TOMDOCSH_VERSION\)=.*/\1=\"$(TOMDOCSH_VERSION)\"/" tomdoc.sh > \
	'$(DESTDIR)$(bindir)/tomdoc.sh'
	chmod 755 '$(DESTDIR)$(bindir)/tomdoc.sh'

uninstall:
	$(RM) '$(DESTDIR)$(bindir)/tomdoc.sh'

.PHONY: all fmt install lint test uninstall
