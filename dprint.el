;;; dprint.el --- Code formatting powered by dprint  -*- lexical-binding: t; -*-

;; Copyright (C) 2022  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
;; Version: 0.1.0
;; Package-Requires: ((emacs "25.1"))
;; Keywords: tools
;; URL: https://github.com/conao3/dprint.el

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; Run M-x dprint-prettify to format a file buffer with its project's
;; dprint configuration.  Enable `dprint-format-on-save-mode' to format
;; the buffer before saving.

;;; Code:

(require 'subr-x)

(defgroup dprint nil
  "Code formatting powered by dprint."
  :group 'tools
  :prefix "dprint-"
  :link '(url-link :tag "dprint" "https://github.com/dprint/dprint")
  :link '(url-link :tag "dprint.el" "https://github.com/conao3/dprint.el"))

(defcustom dprint-executable "dprint"
  "Executable used to run dprint."
  :type 'string)

(defcustom dprint-config-file nil
  "Use this local configuration file instead of project discovery.
When nil, let dprint discover its configuration.  Resolve relative names
from the visited file's directory."
  :type '(choice (const :tag "Discover the project configuration" nil)
                 file))

(defun dprint--process-file-name (file)
  "Return absolute local FILE without the Emacs \"/:\" quoting prefix."
  (if (string-prefix-p "/:" file) (substring file 2) file))

(defun dprint--config-arguments ()
  "Return the optional command arguments for the configured file."
  (when dprint-config-file
    (unless (and (stringp dprint-config-file)
                 (not (string-empty-p dprint-config-file)))
      (user-error "Set dprint-config-file to a nonempty file name or nil"))
    (let ((config (expand-file-name dprint-config-file)))
      (when (file-remote-p config)
        (user-error "Use a local dprint configuration file"))
      (unless (and (file-regular-p config) (file-readable-p config))
        (user-error "Cannot read dprint configuration file %s" config))
      (list "--config" (dprint--process-file-name config)))))

(defun dprint--location (position)
  "Return the line and column at POSITION."
  (save-excursion
    (goto-char position)
    (cons (line-number-at-pos) (current-column))))

(defun dprint--position (location)
  "Return the buffer position closest to line and column LOCATION."
  (save-excursion
    (goto-char (point-min))
    (forward-line (1- (car location)))
    (move-to-column (cdr location))
    (point)))

(defun dprint--replace (output)
  "Apply formatter OUTPUT to the current buffer."
  (atomic-change-group
    (if (fboundp 'replace-buffer-contents)
        (replace-buffer-contents output)
      ;; Emacs 25 has no diff-based replacement primitive.
      (let ((location (dprint--location (point)))
            (mark-location (and (mark t) (dprint--location (mark t))))
            (windows
             (mapcar (lambda (window)
                       (list window
                             (dprint--location (window-start window))
                             (dprint--location (window-point window))))
                     (get-buffer-window-list nil nil t))))
        (delete-region (point-min) (point-max))
        (insert-buffer-substring output)
        (dolist (state windows)
          (let ((window (nth 0 state)))
            (set-window-start window (dprint--position (nth 1 state)) t)
            (set-window-point window (dprint--position (nth 2 state)))))
        (when mark-location
          (set-marker (mark-marker) (dprint--position mark-location)))
        (goto-char (dprint--position location))))))

(defun dprint--run (executable file config output stderr)
  "Run EXECUTABLE to format FILE, passing the CONFIG arguments.
Send the current buffer as input and write results to OUTPUT and STDERR."
  (let* ((coding-system-for-read 'utf-8)
         (status
          (condition-case err
              ;; A unibyte buffer holds the file's bytes, not characters.
              (let ((coding-system-for-read
                     (if enable-multibyte-characters 'utf-8 'no-conversion))
                    (coding-system-for-write
                     (if enable-multibyte-characters
                         'utf-8-unix
                       'no-conversion)))
                (apply #'call-process-region (point-min) (point-max)
                       executable nil (list output stderr) nil
                       "fmt" (append config
                                     (list "--stdin"
                                           (dprint--process-file-name file)))))
            (file-error
             (user-error "Could not run dprint: %s"
                         (error-message-string err))))))
    (unless (eq status 0)
      (let ((diagnostic
             (with-temp-buffer
               (insert-file-contents stderr)
               (string-trim (buffer-string)))))
        (user-error "Formatting with dprint failed (%s)%s" status
                    (if (string-empty-p diagnostic)
                        ""
                      (concat ": " diagnostic)))))))

;;;###autoload
(defun dprint-prettify ()
  "Format the current file buffer with dprint.
Widen a narrowed buffer for formatting, then restore its restriction.
Signal a user error if dprint fails."
  (interactive "*")
  (barf-if-buffer-read-only)
  (unless buffer-file-name
    (user-error "Open a file before formatting with dprint"))
  (let* ((file (expand-file-name buffer-file-name))
         (default-directory (file-name-directory file)))
    (when (file-remote-p file)
      (user-error "Open a local file to format with dprint"))
    (unless (file-directory-p default-directory)
      (user-error "Cannot format a file in a missing directory: %s"
                  default-directory))
    (let ((config (dprint--config-arguments))
          (executable (executable-find dprint-executable)))
      (unless executable
        (user-error "Cannot find dprint executable %s" dprint-executable))
      (let ((output (generate-new-buffer " *dprint output*"))
            (bounds (and (buffer-narrowed-p)
                         (not (fboundp 'replace-buffer-contents))
                         (cons (point-min) (point-max))))
            (multibyte enable-multibyte-characters)
            stderr)
        (with-current-buffer output (set-buffer-multibyte multibyte))
        (unwind-protect
            (let (locations)
              (save-restriction
                (widen)
                (setq stderr (make-temp-file "dprint-stderr-"))
                (dprint--run executable file config output stderr)
                ;; Avoid touching the undo list and modified flag on a no-op.
                (unless (equal (buffer-substring-no-properties
                                (point-min) (point-max))
                               (with-current-buffer output (buffer-string)))
                  (when bounds
                    (setq locations (cons (dprint--location (car bounds))
                                          (dprint--location (cdr bounds)))))
                  (dprint--replace output)))
              (when locations
                ;; Whole-buffer replacement on Emacs 25 loses the saved bounds.
                (widen)
                (narrow-to-region (dprint--position (car locations))
                                  (dprint--position (cdr locations)))))
          (kill-buffer output)
          (when stderr (delete-file stderr)))))))

(defun dprint--before-save ()
  "Format before saving, reporting any error in the echo area."
  (condition-case err
      (dprint-prettify)
    (error (message "%s" (error-message-string err)))))

;;;###autoload
(define-minor-mode dprint-format-on-save-mode
  "Format the current buffer with dprint before saving.
If formatting fails, report the error and save the unformatted edits."
  :lighter " dprint"
  (if dprint-format-on-save-mode
      (add-hook 'before-save-hook #'dprint--before-save nil t)
    (remove-hook 'before-save-hook #'dprint--before-save t)))

(provide 'dprint)
;;; dprint.el ends here
