;;; dprint-tests.el --- Tests for dprint  -*- lexical-binding: t; -*-

;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Commentary:

;; Exercise the formatter commands with a local dprint stand-in.

;;; Code:

(require 'ert)
(require 'dprint)

(defmacro dprint-test--with-file (script &rest body)
  "Run BODY in a test file buffer with a formatter running SCRIPT."
  (declare (indent 1))
  `(let* ((directory (make-temp-file "dprint-test-" t))
          (file (expand-file-name "入力 file.json" directory))
          (dprint-executable (expand-file-name "dprint" directory))
          (process-environment (copy-sequence process-environment))
          (make-backup-files nil)
          (create-lockfiles nil)
          buffer)
     (unwind-protect
         (progn
           (with-temp-file (expand-file-name "dprint.json" directory))
           (with-temp-file dprint-executable
             (insert "#!/bin/sh\n"
                     "test \"$#\" -eq 3 && test \"$1\" = fmt && "
                     "test \"$2\" = --stdin && "
                     "test \"$3\" = \"$DPRINT_TEST_FILE\" && "
                     "test -f dprint.json || exit 42\n"
                     ,script "\n"))
           (set-file-modes dprint-executable #o700)
           (setenv "DPRINT_TEST_FILE" file)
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

(ert-deftest dprint-test-reports-missing-executable ()
  (dprint-test--with-file "cat"
    (let ((dprint-executable (expand-file-name "missing" directory)))
      (should-error (dprint-prettify) :type 'user-error))))

;;; dprint-tests.el ends here
