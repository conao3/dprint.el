;;; dprint-tests.el --- Tests for dprint  -*- lexical-binding: t; -*-

;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Commentary:

;; Exercise the formatter commands with a local dprint stand-in.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'dprint)

(defmacro dprint-test--with-file (script &rest body)
  "Run BODY in a test file buffer with a formatter running SCRIPT."
  (declare (indent 1))
  `(let* ((directory (make-temp-file "dprint-test-" t))
          (file (expand-file-name "入力 file.json" directory))
          (dprint-executable (expand-file-name "dprint" directory))
          (dprint-config-file nil)
          (process-environment (copy-sequence process-environment))
          (make-backup-files nil)
          (create-lockfiles nil)
          buffer)
     (unwind-protect
         (progn
           (with-temp-file (expand-file-name "dprint.json" directory))
           (with-temp-file dprint-executable
             (insert "#!/bin/sh\n"
                     "test \"$1\" = fmt || exit 42\n"
                     "shift\n"
                     "if test -n \"$DPRINT_TEST_CONFIG\"; then\n"
                     "  test \"$1\" = --config && "
                     "test \"$2\" = \"$DPRINT_TEST_CONFIG\" || exit 43\n"
                     "  shift 2\n"
                     "fi\n"
                     "test \"$#\" -eq 2 && test \"$1\" = --stdin && "
                     "test \"$2\" = \"$DPRINT_TEST_FILE\" && "
                     "test -f dprint.json || exit 42\n"
                     ,script "\n"))
           (set-file-modes dprint-executable #o700)
           (setenv "DPRINT_TEST_FILE" file)
           (setenv "DPRINT_TEST_CONFIG" nil)
           (setq buffer (find-file-noselect file))
           (with-current-buffer buffer ,@body))
       (when (buffer-live-p buffer)
         (with-current-buffer buffer (set-buffer-modified-p nil))
         (kill-buffer buffer))
       (delete-directory directory t))))

(ert-deftest dprint-test-formats-utf8-with-project-cwd ()
  (dprint-test--with-file "sed 's/:/: /'; printf 'warning\n' >&2"
    (insert "{\"name\":\"日本語😀\"}\n")
    (let ((default-directory temporary-file-directory))
      (dprint-prettify))
    (should (equal (buffer-string) "{\"name\": \"日本語😀\"}\n"))
    (should-not (file-exists-p buffer-file-name))))

(ert-deftest dprint-test-uses-explicit-config-from-file-directory ()
  (dprint-test--with-file "sed 's/:/: /'"
    (let* ((dprint-config-file "formatter 設定.json")
           (config (expand-file-name dprint-config-file directory))
           (default-directory temporary-file-directory))
      (with-temp-file config (insert "{}\n"))
      (setenv "DPRINT_TEST_CONFIG" config)
      (insert "{\"a\":1}\n")
      (call-interactively #'dprint-prettify)
      (should (equal (buffer-string) "{\"a\": 1}\n")))))

(ert-deftest dprint-test-uses-absolute-config-on-save ()
  (dprint-test--with-file "sed 's/:/: /'"
    (let ((dprint-config-file (expand-file-name "alternate.json" directory)))
      (with-temp-file dprint-config-file (insert "{}\n"))
      (setenv "DPRINT_TEST_CONFIG" dprint-config-file)
      (dprint-format-on-save-mode 1)
      (insert "{\"a\":1}\n")
      (save-buffer)
      (should (equal (with-temp-buffer
                       (insert-file-contents file)
                       (buffer-string))
                     "{\"a\": 1}\n")))))

(ert-deftest dprint-test-rejects-invalid-config-before-starting ()
  (dprint-test--with-file "exit 99"
    (insert "{\"a\":1}\n")
    (dolist (setting (list "" 'invalid "missing.json" directory
                           "/ssh:dprint-test.invalid:/config.json"))
      (let ((dprint-config-file setting))
        (should (string-match-p
                 "dprint.config"
                 (error-message-string
                  (should-error (dprint-prettify) :type 'user-error))))))
    (should (equal (buffer-string) "{\"a\":1}\n"))))

(ert-deftest dprint-test-replaces-buffer-with-empty-output ()
  (dprint-test--with-file "cat >/dev/null"
    (insert "remove this\n")
    (dprint-prettify)
    (should (equal (buffer-string) ""))))

(ert-deftest dprint-test-unchanged-output-does-not-edit-buffer ()
  (dprint-test--with-file "cat"
    (insert "{\"a\":1}\n")
    (buffer-enable-undo)
    (setq buffer-undo-list nil)
    (set-buffer-modified-p nil)
    (let ((tick (buffer-chars-modified-tick)))
      (dprint-prettify)
      (should (= tick (buffer-chars-modified-tick)))
      (should-not (buffer-modified-p))
      (should-not buffer-undo-list))))

(ert-deftest dprint-test-reports-error-and-discards-partial-stdout ()
  (dprint-test--with-file "printf 'partial output'; printf '構文エラー\n' >&2; exit 7"
    (insert "{invalid")
    (goto-char 3)
    (let ((tick (buffer-chars-modified-tick))
          (err (should-error (dprint-prettify) :type 'user-error)))
      (should (string-match-p "Formatting with dprint failed (7): 構文エラー"
                              (error-message-string err)))
      (should (= tick (buffer-chars-modified-tick)))
      (should (= 3 (point)))
      (should (equal (buffer-string) "{invalid")))))

(ert-deftest dprint-test-save-mode-is-buffer-local ()
  (dprint-test--with-file "sed 's/:/: /'"
    (let ((other (generate-new-buffer " *dprint test*")))
      (unwind-protect
          (progn
            (dprint-format-on-save-mode 1)
            (should (with-current-buffer other
                      (not (memq #'dprint--before-save before-save-hook))))
            (insert "{\"a\":1}\n")
            (save-buffer)
            (should (equal (buffer-string) "{\"a\": 1}\n"))
            (should (equal (buffer-string)
                           (with-temp-buffer
                             (insert-file-contents file)
                             (buffer-string))))
            (dprint-format-on-save-mode -1)
            (erase-buffer)
            (insert "{\"a\":2}\n")
            (save-buffer)
            (should (equal (buffer-string) "{\"a\":2}\n")))
        (kill-buffer other)))))

(ert-deftest dprint-test-save-failure-writes-the-user-edits ()
  (dprint-test--with-file "printf 'bad output'; printf 'parse failure\n' >&2; exit 1"
    (dprint-format-on-save-mode 1)
    (let (saved)
      (add-hook 'before-save-hook (lambda () (setq saved t)) t t)
      (insert "{invalid\n")
      (save-buffer)
      (should saved)
      (should (equal (buffer-string) "{invalid\n"))
      (should (equal (buffer-string)
                     (with-temp-buffer
                       (insert-file-contents file)
                       (buffer-string)))))))

(ert-deftest dprint-test-formats-the-whole-narrowed-buffer ()
  (dprint-test--with-file "sed 's/:/: /'"
    (insert "{\n\"a\":1,\n\"b\":2\n}\n")
    (goto-char (point-min))
    (forward-line 1)
    (narrow-to-region (point) (line-beginning-position 2))
    (dprint-prettify)
    (should (equal (buffer-string) "\"a\": 1,\n"))
    (widen)
    (should (equal (buffer-string) "{\n\"a\": 1,\n\"b\": 2\n}\n"))))

(ert-deftest dprint-test-preserves-point-and-window-start ()
  (dprint-test--with-file "sed '1s/^/ /'"
    (save-window-excursion
      (switch-to-buffer buffer)
      (insert "header\n" (make-string 200 ?x) "\nviewport\nfocus here\n")
      (goto-char (point-min))
      (search-forward "focus ")
      (let ((window (selected-window))
            (start (line-beginning-position 0)))
        (set-window-start window start)
        (set-window-hscroll window 2)
        (dprint-prettify)
        (should (looking-at "here"))
        (should (= (1+ start) (window-start window)))
        (should (= 2 (window-hscroll window)))))))

(ert-deftest dprint-test-legacy-replacement-preserves-point-mark-and-narrowing ()
  (dprint-test--with-file "sed '1s/^/ /;2s/:/: /'"
    (insert "{\n\"a\":1,\n\"b\":2\n}\n")
    (goto-char (point-min))
    (forward-line 1)
    (set-mark (+ 2 (point)))
    (narrow-to-region (point) (line-beginning-position 2))
    (forward-char 1)
    (cl-letf (((symbol-function 'replace-buffer-contents) nil))
      (dprint-prettify))
    (should (buffer-narrowed-p))
    (should (= (point) (1+ (point-min))))
    (should (= (mark) (+ 2 (point-min))))
    (should (equal (buffer-string) "\"a\": 1,\n"))
    (widen)
    (should (equal (buffer-string) " {\n\"a\": 1,\n\"b\":2\n}\n"))))

(ert-deftest dprint-test-preserves-bytes-in-unibyte-buffer ()
  (dolist (legacy '(nil t))
    (dprint-test--with-file "sed 's/:/: /'"
      (set-buffer-multibyte nil)
      (setq buffer-file-coding-system 'no-conversion)
      (insert (encode-coding-string "{\"a\":\"日本語😀\"}\r\n" 'utf-8))
      (if legacy
          (cl-letf (((symbol-function 'replace-buffer-contents) nil))
            (dprint-prettify))
        (dprint-prettify))
      (should-not enable-multibyte-characters)
      (should (equal (buffer-string)
                     (encode-coding-string "{\"a\": \"日本語😀\"}\r\n"
                                           'utf-8))))))

(ert-deftest dprint-test-reports-utf8-error-in-unibyte-buffer ()
  (dprint-test--with-file "printf '構文エラー\n' >&2; exit 7"
    (set-buffer-multibyte nil)
    (insert "{invalid")
    (should (string-match-p
             "構文エラー"
             (error-message-string
              (should-error (dprint-prettify) :type 'user-error))))))

(ert-deftest dprint-test-unquotes-file-and-config-names ()
  (dprint-test--with-file "sed 's/:/: /'"
    (let* ((config (expand-file-name "alternate.json" directory))
           (dprint-config-file (concat "/:" config))
           (buffer-file-name (concat "/:" file)))
      (with-temp-file config (insert "{}\n"))
      (setenv "DPRINT_TEST_CONFIG" config)
      (insert "{\"a\":1}\n")
      (dprint-prettify)
      (should (equal (buffer-string) "{\"a\": 1}\n")))))

(ert-deftest dprint-test-reports-launch-error-and-cleans-up ()
  (dprint-test--with-file "exit 99"
    (insert "original text\n")
    (let (output stderr)
      (cl-letf (((symbol-function 'call-process-region)
                 (lambda (_start _end _program _delete destination
                          _display &rest _args)
                   (setq output (car destination)
                         stderr (cadr destination))
                   (signal 'file-error '("Failed to start test formatter")))))
        (should (string-match-p
                 "Could not run dprint:.*Failed to start test formatter"
                 (error-message-string
                  (should-error (dprint-prettify) :type 'user-error)))))
      (should stderr)
      (should-not (file-exists-p stderr))
      (should output)
      (should-not (buffer-live-p output)))
    (should (equal (buffer-string) "original text\n"))))

(ert-deftest dprint-test-rejects-read-only-buffer-before-starting ()
  (dprint-test--with-file "exit 99"
    (insert "original text\n")
    (let ((buffer-read-only t))
      (should-error (dprint-prettify) :type 'buffer-read-only))
    (should (equal (buffer-string) "original text\n"))))

(ert-deftest dprint-test-rejects-non-file-and-remote-buffers ()
  (with-temp-buffer
    (should (string-match-p
             "Open a file"
             (error-message-string
              (should-error (dprint-prettify) :type 'user-error))))
    (let ((buffer-file-name "/ssh:dprint-test.invalid:/example.json"))
      (should (string-match-p
               "Open a local file"
               (error-message-string
                (should-error (dprint-prettify) :type 'user-error)))))))

(ert-deftest dprint-test-reports-missing-file-directory ()
  (dprint-test--with-file "exit 99"
    (let ((buffer-file-name (expand-file-name "missing/example.json" directory)))
      (should (string-match-p
               "missing directory"
               (error-message-string
                (should-error (dprint-prettify) :type 'user-error)))))))

(ert-deftest dprint-test-reports-missing-executable ()
  (dprint-test--with-file "cat"
    (let* ((dprint-executable (expand-file-name "missing" directory))
           (err (should-error (dprint-prettify) :type 'user-error))
           (message (error-message-string err)))
      (should (string-match-p "Cannot find dprint executable" message))
      (should (string-match-p (regexp-quote dprint-executable) message)))))

;;; dprint-tests.el ends here
