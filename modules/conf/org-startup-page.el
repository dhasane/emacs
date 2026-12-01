;;; org-startup-page.el --- Startup page listing open org TODOs  -*- lexical-binding: t; -*-

;;; Commentary:
;;; Replaces the default Emacs splash screen with a buffer listing every
;;; open TODO item from `org-agenda-files'.  RET or click jumps to the item,
;;; `g' refreshes, `q' buries the buffer.

;;; Code:

(require 'org)

(defvar dh/startup-page-buffer "*Startup*"
  "Name of the startup page buffer.")

(defun dh/startup-page--collect ()
  "Return open TODO entries from `org-agenda-files' as (STATE TITLE FILE POS)."
  (let (items)
    (dolist (file (org-agenda-files))
      (when (file-readable-p file)
        (with-temp-buffer
          (insert-file-contents file)
          (delay-mode-hooks (org-mode))
          (org-map-entries
           (lambda ()
             (push (list (org-get-todo-state)
                         (org-get-heading t t t t)
                         file
                         (point))
                   items))
           "/!-DONE" nil))))
    (nreverse items)))

(defun dh/startup-page--open (file pos)
  "Visit FILE at POS and reveal the entry."
  (find-file file)
  (goto-char pos)
  (when (derived-mode-p 'org-mode)
    (org-reveal)))

(defun dh/startup-page--insert-item (item)
  "Insert a clickable line for ITEM."
  (pcase-let ((`(,_state ,title ,file ,pos) item))
    (insert " • ")
    (insert-text-button
     title
     'action (lambda (_) (dh/startup-page--open file pos))
     'follow-link t
     'help-echo (format "%s" (abbreviate-file-name file)))
    (insert "\n")))

(defvar dh/startup-page-mode-map
  (let ((map (make-sparse-keymap)))
    (set-keymap-parent map special-mode-map)
    (define-key map (kbd "g") #'dh/startup-page-reload)
    (define-key map (kbd "RET") #'push-button)
    (define-key map (kbd "n") #'forward-button)
    (define-key map (kbd "p") #'backward-button)
    map)
  "Keymap for `dh/startup-page-mode'.")

(define-derived-mode dh/startup-page-mode special-mode "Startup"
  "Major mode for the startup page."
  (setq-local indicate-empty-lines nil
              indicate-buffer-boundaries nil))

(defvar-local dh/startup-page--width 0
  "Width in columns of the widest line on the page.")

(defun dh/startup-page--available (win)
  "Return columns of text area in WIN, ignoring any margins already set."
  (let ((m (window-margins win)))
    (+ (window-body-width win) (or (car m) 0) (or (cdr m) 0))))

(defun dh/startup-page--center (&optional window)
  "Center the page horizontally in WINDOW using window margins."
  (dolist (win (if window (list window)
                 (get-buffer-window-list (current-buffer) nil t)))
    (let ((margin (max 0 (/ (- (dh/startup-page--available win)
                               dh/startup-page--width)
                            2))))
      (set-window-margins win margin margin))))

(defvar dh/startup-page-min-width 70
  "Minimum width in columns of the startup page block.")

(defvar dh/startup-page-order '("WORK" "TODO" "WAIT" "BLOCK")
  "Order in which TODO states are grouped on the startup page.
States not listed here follow, in order of appearance.")

(defun dh/startup-page--group (items)
  "Group ITEMS by state, returning a list of (STATE . ITEMS) in display order."
  (let* ((states (delete-dups (mapcar #'car items)))
         (ordered (append (seq-filter (lambda (s) (member s states))
                                      dh/startup-page-order)
                          (seq-remove (lambda (s) (member s dh/startup-page-order))
                                      states))))
    (mapcar (lambda (state)
              (cons state (seq-filter (lambda (i) (equal (car i) state)) items)))
            ordered)))

;;; Outdated elpaca packages

(defvar dh/startup-page--outdated nil
  "Outdated package count, `checking', or nil when unavailable.")

(defvar dh/startup-page--outdated-names nil
  "Sorted names of outdated packages found by the last check.")

(defvar dh/startup-page-outdated-max-listed 10
  "Maximum number of outdated package names listed on the startup page.")

(defun dh/startup-page--outdated-text ()
  "Return the text of the outdated packages line and package list."
  (propertize
   (pcase dh/startup-page--outdated
     ('checking "Outdated packages: checking...")
     ((pred integerp)
      (let* ((names dh/startup-page--outdated-names)
             (shown (seq-take names dh/startup-page-outdated-max-listed))
             (more (- (length names) (length shown))))
        (concat (format "Outdated packages: %d" dh/startup-page--outdated)
                (mapconcat (lambda (n) (concat "\n  " n)) shown "")
                (when (> more 0) (format "\n  ... and %d more" more)))))
     (_ "Outdated packages: n/a"))
   'face (if (and (integerp dh/startup-page--outdated)
                  (> dh/startup-page--outdated 0))
             'warning 'font-lock-comment-face)
   'dh/startup-outdated t))

(defun dh/startup-page--update-outdated-line ()
  "Replace the outdated packages line in the startup buffer, if present."
  (when-let* ((buf (get-buffer dh/startup-page-buffer)))
    (with-current-buffer buf
      (save-excursion
        (let ((inhibit-read-only t)
              (pos (text-property-any (point-min) (point-max)
                                      'dh/startup-outdated t)))
          (when pos
            (goto-char pos)
            (delete-region pos (next-single-property-change
                                pos 'dh/startup-outdated nil (point-max)))
            (insert (dh/startup-page--outdated-text))))))))

(defun dh/startup-page--outdated-dirs ()
  "Return unique source directories of packages queued in elpaca."
  (when (and (featurep 'elpaca) (fboundp 'elpaca--queued))
    (seq-uniq
     (seq-filter #'file-directory-p
                 (mapcar (lambda (q) (elpaca<-source-dir (cdr q)))
                         (elpaca--queued)))
     #'equal)))

(defvar dh/startup-page-fetch-jobs 8
  "Maximum number of parallel git fetches when checking for outdated packages.")

(defun dh/startup-page--check-outdated ()
  "Fetch every elpaca package repo, then count those behind upstream.
Runs asynchronously.  If a fetch fails (e.g. offline), that repo is judged
by its last successful fetch."
  (let ((queue (dh/startup-page--outdated-dirs)))
    (if (null queue)
        (setq dh/startup-page--outdated nil)
      (let ((pending (length queue)) (names nil) (running 0) start)
        (setq dh/startup-page--outdated 'checking)
        (setq start
              (lambda ()
                (while (and queue (< running dh/startup-page-fetch-jobs))
                  (let* ((dir (pop queue))
                         (default-directory (file-name-as-directory dir))
                         (process-environment
                          (cons "GIT_TERMINAL_PROMPT=0" process-environment))
                         (out (generate-new-buffer " *startup-outdated*" t)))
                    (cl-incf running)
                    (make-process
                     :name "startup-outdated"
                     :buffer out
                     :command '("sh" "-c" "git fetch -q >/dev/null 2>&1; git rev-list --count 'HEAD..@{upstream}' 2>/dev/null")
                     :noquery t
                     :sentinel
                     (lambda (proc _event)
                       (unless (process-live-p proc)
                         (when (> (string-to-number
                                   (with-current-buffer out (buffer-string)))
                                  0)
                           (push (file-name-nondirectory
                                  (directory-file-name dir))
                                 names))
                         (kill-buffer out)
                         (cl-decf running)
                         (if (zerop (cl-decf pending))
                             (progn (setq dh/startup-page--outdated-names (sort names #'string<)
                                        dh/startup-page--outdated (length names))
                                    (dh/startup-page--update-outdated-line))
                           (funcall start)))))))))
        (funcall start)))))

(defun dh/startup-page-refresh ()
  "Rebuild the startup page, grouped by state and centered in the window."
  (interactive)
  (let* ((inhibit-read-only t)
         (groups (dh/startup-page--group (dh/startup-page--collect)))
         (win (get-buffer-window (current-buffer)))
         (width (min (apply #'max dh/startup-page-min-width
                            (mapcar (lambda (i) (+ 4 (string-width (nth 1 i))))
                                    (apply #'append (mapcar #'cdr groups))))
                     ;; leave a column spare so the rule never wraps
                     (if win (1- (dh/startup-page--available win)) most-positive-fixnum)))
         (rule (make-string width ?─))
         ;; title + rule + blank, then per group: header + items + blank
         (height (+ 3 (if groups
                          (apply #'+ (mapcar (lambda (g) (+ 2 (length (cdr g)))) groups))
                        1)
                      2))
         (top (if win (max 0 (/ (- (window-body-height win) height) 2)) 0)))
    (erase-buffer)
    (insert (make-string top ?\n)
            (propertize "Open TODOs" 'face 'bold) "\n" rule "\n\n")
    (if (null groups)
        (insert "Nothing to do.\n")
      (dolist (group groups)
        (insert (propertize (format "%s (%d)" (car group) (length (cdr group)))
                            'face 'font-lock-keyword-face)
                "\n")
        (dolist (item (cdr group))
          (dh/startup-page--insert-item item))
        (insert "\n")))
    (insert (dh/startup-page--outdated-text) "\n")
    (setq dh/startup-page--width width)
    (dh/startup-page--center)
    (goto-char (point-min))
    (ignore-errors (forward-button 1))))

(defun dh/startup-page-reload ()
  "Recheck outdated packages and rebuild the startup page."
  (interactive)
  (dh/startup-page--check-outdated)
  (dh/startup-page-refresh))

(defun dh/startup-page ()
  "Show the startup page."
  (interactive)
  (with-current-buffer (get-buffer-create dh/startup-page-buffer)
    (dh/startup-page-mode)
    (add-hook 'window-configuration-change-hook
              #'dh/startup-page--center nil t)
    (switch-to-buffer (current-buffer))
    (dh/startup-page--check-outdated)
    (dh/startup-page-refresh)
    (current-buffer)))

(setq inhibit-startup-screen t
      initial-buffer-choice #'dh/startup-page)

(provide 'org-startup-page)
;;; org-startup-page.el ends here
