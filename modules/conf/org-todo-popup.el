;;; org-todo-popup.el --- Summary  -*- lexical-binding: t; -*-
;;; Commentary:
;;; Popup window showing org TODO items

;;; Code:

(defvar dh/org-todo-popup-order '("WORK" "TODO" "WAIT" "BLOCK")
  "Order in which TODO states appear in the popup.")

(defun dh/org-todo-popup ()
  "Show org TODO items in a popup window."
  (interactive)
  (let* ((buf (get-buffer-create "*Org Todo Popup*"))
         (todos (dh/org-todo-popup--collect)))
    (with-current-buffer buf
      (dh/org-todo-popup--render todos))
    (dh/org-todo-popup--display buf)))

(defun dh/org-todo-popup--render (todos)
  "Render TODOS into the current buffer."
  (let ((inhibit-read-only t))
    (erase-buffer)
    (special-mode)
    (insert (propertize "  TODO List" 'face '(:height 1.3 :weight bold))
            (propertize "  [t] cycle  [p] priority  [d] done  [RET] goto  [q] close\n" 'face 'font-lock-comment-face))
    (insert (make-string 40 ?─) "\n\n")
    (if todos
        (dolist (item todos)
          (let ((state (plist-get item :state))
                (title (plist-get item :title))
                (file  (plist-get item :file))
                (marker (plist-get item :marker))
                (priority (plist-get item :priority))
                (beg (point)))
            (insert (propertize (format "  %-6s" state)
                                'face (dh/org-todo-popup--state-face state))
                    (if priority
                        (propertize (format " [#%c] " priority)
                                    'face (dh/org-todo-popup--priority-face priority))
                      "      ")
                    (format " %s" title)
                    (propertize (format "  (%s)" (file-name-nondirectory file))
                                'face 'font-lock-comment-face)
                    "\n")
            (put-text-property beg (point) 'dh/org-marker marker)))
      (insert "  No TODO items found.\n"))
    (goto-char (point-min))
    (local-set-key (kbd "t") #'dh/org-todo-popup-cycle)
    (local-set-key (kbd "p") #'dh/org-todo-popup-priority)
    (local-set-key (kbd "d") #'dh/org-todo-popup-done)
    (local-set-key (kbd "RET") #'dh/org-todo-popup-goto)
    (when (bound-and-true-p evil-local-mode)
      (setq-local evil-normal-state-local-map
                  (let ((map (make-sparse-keymap)))
                    (define-key map (kbd "t") #'dh/org-todo-popup-cycle)
                    (define-key map (kbd "p") #'dh/org-todo-popup-priority)
                    (define-key map (kbd "d") #'dh/org-todo-popup-done)
                    (define-key map (kbd "RET") #'dh/org-todo-popup-goto)
                    (define-key map (kbd "q") #'quit-window)
                    map))
      (evil-normalize-keymaps))))

(defvar dh/org-todo-popup-states '("TODO" "WORK" "WAIT" "BLOCK")
  "States available for selection (excluding DONE).")

(defun dh/org-todo-popup-cycle ()
  "Select a TODO state for the item on the current line."
  (interactive)
  (when-let ((marker (get-text-property (point) 'dh/org-marker)))
    (when (marker-buffer marker)
      (let* ((current (with-current-buffer (marker-buffer marker)
                        (goto-char marker)
                        (org-get-todo-state)))
             (next (completing-read (format "State [%s]: " current)
                                    dh/org-todo-popup-states nil t)))
        (with-current-buffer (marker-buffer marker)
          (goto-char marker)
          (org-todo next))
        (message "State: %s → %s" current next)
        (dh/org-todo-popup--refresh)))))

(defvar dh/org-todo-popup-priorities '("A" "B" "C" "none")
  "Priorities available for selection.  \"none\" removes the priority.")

(defun dh/org-todo-popup-priority ()
  "Set the org priority of the item on the current line."
  (interactive)
  (when-let ((marker (get-text-property (point) 'dh/org-marker)))
    (when (marker-buffer marker)
      (let ((choice (completing-read "Priority: " dh/org-todo-popup-priorities nil t)))
        (with-current-buffer (marker-buffer marker)
          (goto-char marker)
          (if (string= choice "none")
              (org-priority 'remove)
            (org-priority (string-to-char choice)))
          (save-buffer))
        (message "Priority: %s" choice)
        (dh/org-todo-popup--refresh)))))

(defun dh/org-todo-popup-goto ()
  "Jump to the org heading of the item on the current line."
  (interactive)
  (when-let ((marker (get-text-property (point) 'dh/org-marker)))
    (when (marker-buffer marker)
      (quit-window)
      (switch-to-buffer (marker-buffer marker))
      (goto-char marker)
      (org-reveal))))

(defun dh/org-todo-popup-done ()
  "Mark the item on the current line as DONE."
  (interactive)
  (when-let ((marker (get-text-property (point) 'dh/org-marker)))
    (when (marker-buffer marker)
      (with-current-buffer (marker-buffer marker)
        (goto-char marker)
        (org-todo "DONE"))
      (dh/org-todo-popup--refresh))))

(defun dh/org-todo-popup--refresh ()
  "Refresh the popup contents."
  (let ((line (line-number-at-pos)))
    (dh/org-todo-popup--render (dh/org-todo-popup--collect))
    (goto-char (point-min))
    (forward-line (1- line))))

(defun dh/org-todo-popup--collect ()
  "Collect TODO items from `org-agenda-files', sorted by `dh/org-todo-popup-order'."
  (let (items)
    (dolist (file (org-agenda-files))
      (when (file-exists-p file)
        (with-current-buffer (find-file-noselect file)
          (org-map-entries
           (lambda ()
             (let ((state (org-get-todo-state)))
               (when (and state (not (string= state "DONE")))
                 (push (list :state state
                             :title (org-get-heading t t t t)
                             :priority (dh/org-todo-popup--priority-at-point)
                             :file file
                             :marker (point-marker))
                       items))))))))
    (sort (nreverse items)
          (lambda (a b)
            (let ((sa (or (cl-position (plist-get a :state) dh/org-todo-popup-order :test #'string=) 99))
                  (sb (or (cl-position (plist-get b :state) dh/org-todo-popup-order :test #'string=) 99))
                  (pa (or (plist-get a :priority) 999))
                  (pb (or (plist-get b :priority) 999)))
              (or (< sa sb)
                  (and (= sa sb) (< pa pb))))))))

(defun dh/org-todo-popup--priority-at-point ()
  "Return the priority character of the heading at point, or nil."
  (save-excursion
    (org-back-to-heading t)
    (when (looking-at org-priority-regexp)
      (string-to-char (match-string 2)))))

(defun dh/org-todo-popup--priority-face (priority)
  "Return face for PRIORITY character."
  (pcase priority
    (?A '(:foreground "red" :weight bold))
    (?B '(:foreground "orange"))
    (_  '(:foreground "gray60"))))

(defun dh/org-todo-popup--state-face (state)
  "Return face for todo STATE."
  (pcase state
    ("TODO"  '(:foreground "cyan" :weight bold))
    ("WORK"  '(:foreground "orange" :weight bold))
    ("WAIT"  '(:foreground "purple" :weight bold))
    ("BLOCK" '(:foreground "red" :weight bold))
    (_       '(:weight bold))))

(defun dh/org-todo-popup--display (buf &optional no-select)
  "Display BUF as a bottom popup.  Select it unless NO-SELECT is non-nil."
  (let* ((height (min 25 (with-current-buffer buf
                           (+ 2 (count-lines (point-min) (point-max))))))
         (win (display-buffer-in-side-window
               buf
               `((side . bottom)
                 (window-height . ,height)
                 (slot . 0)))))
    (unless no-select (select-window win))
    (set-window-dedicated-p win t)))

;;; Periodic popup

(defcustom dh/org-todo-popup-times '("11:00" "14:00" "17:00")
  "Daily times (HH:MM, 24h) at which the TODO list pops up."
  :type '(repeat string)
  :group 'org)

(defcustom dh/org-todo-popup-duration nil
  "Seconds the automatic popup stays open.  Nil keeps it until closed."
  :type '(choice (const nil) integer)
  :group 'org)

(defvar dh/org-todo-popup--timers nil
  "Timers that show the TODO popup at the scheduled times.")

(defun dh/org-todo-popup--auto ()
  "Show the TODO popup without taking focus.
Close it after `dh/org-todo-popup-duration' seconds, if that is set."
  (let ((buf (get-buffer "*Org Todo Popup*")))
    ;; Skip when busy typing in the minibuffer or the popup is already open.
    (unless (or (active-minibuffer-window)
                (and buf (get-buffer-window buf)))
      (let ((todos (dh/org-todo-popup--collect))
            (buf (get-buffer-create "*Org Todo Popup*")))
        (when todos
          (with-current-buffer buf
            (dh/org-todo-popup--render todos))
          (dh/org-todo-popup--display buf t)
          (when dh/org-todo-popup-duration
            (run-with-timer dh/org-todo-popup-duration nil
                            (lambda ()
                              (when-let* ((b (get-buffer "*Org Todo Popup*"))
                                          (w (get-buffer-window b)))
                                ;; Leave it open if the user moved into it.
                                (unless (eq w (selected-window))
                                  (delete-window w)))))))))))

(defun dh/org-todo-popup-timer-start ()
  "Start (or restart) the periodic TODO popup."
  (interactive)
  (dh/org-todo-popup-timer-stop)
  ;; `run-at-time' with a "HH:MM" string fires at the next such time,
  ;; then repeats every 24 hours.
  (setq dh/org-todo-popup--timers
        (mapcar (lambda (time)
                  (run-at-time time (* 24 60 60) #'dh/org-todo-popup--auto))
                dh/org-todo-popup-times))
  (message "Org TODO popup at %s" (string-join dh/org-todo-popup-times ", ")))

(defun dh/org-todo-popup-timer-stop ()
  "Stop the scheduled TODO popups."
  (interactive)
  (mapc #'cancel-timer dh/org-todo-popup--timers)
  (setq dh/org-todo-popup--timers nil))

(dh/org-todo-popup-timer-start)

;;; org-todo-popup.el ends here
