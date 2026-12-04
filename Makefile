EMACS ?= emacs
BATCH = $(EMACS) -Q --batch

.PHONY: build lint test check clean

build:
	$(BATCH) --eval '(setq byte-compile-error-on-warn t)' -f batch-byte-compile dprint.el

define CHECKDOC
(progn
  (checkdoc-file "dprint.el")
  (when (get-buffer "*warn*")
    (with-current-buffer "*warn*"
      (goto-char (point-min))
      (when (re-search-forward "^dprint\\.el:[0-9]+:" nil t)
        (princ (buffer-string))
        (kill-emacs 1)))))
endef

lint:
	$(BATCH) -l checkdoc --eval '$(strip $(CHECKDOC))'

test: build
	$(BATCH) -L . -l test/dprint-tests.el -f ert-run-tests-batch-and-exit

check: lint test

clean:
	rm -f dprint.elc
