EMACS ?= emacs
BATCH = $(EMACS) -Q --batch

.PHONY: build lint test check clean

build:
	$(BATCH) --eval '(setq byte-compile-error-on-warn t)' -f batch-byte-compile dprint.el

define CHECKDOC
(progn
  (defvar dprint-lint-failed nil)
  (advice-add (quote checkdoc-error) :before
              (lambda (&rest _) (setq dprint-lint-failed t)))
  (checkdoc-file "dprint.el")
  (when dprint-lint-failed (kill-emacs 1)))
endef

lint:
	$(BATCH) -l checkdoc --eval '$(strip $(CHECKDOC))'

test: build
	$(BATCH) -L . -l test/dprint-tests.el -f ert-run-tests-batch-and-exit

check: lint test

clean:
	rm -f dprint.elc
