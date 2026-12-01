;;; evil.el --- Summary  -*- lexical-binding: t; -*-
;;; Commentary:
;;; Evil mode and related extensions

;;; code:

(use-package evil
  :demand t
  :general
  (
   :states '(normal motion override)
   :keymaps 'override
   "C-S-k" 'evil-lookup
   "C-s"   'evil-write
   "C-l"   'evil-window-right
   "C-h"   'evil-window-left
   "C-k"   'evil-window-up
   "C-j"   'evil-window-down
   "C-M-q" 'ido-kill-buffer ;'evil-quit
   "C-q"   'close-except-last-window
   ;; [escape] 'evil-ex-nohighlight
   ;; ","   #'hydra-leader/body
   ;; "C-_" 'comment-dwim ; cambiar esto desactiva undo-tree
   ;; "C-/" 'comment-dwim
   )
  (
   :states '(insert normal motion override)
   :keymaps 'override
   "C-q"   'close-except-last-window
   )
  (:states '(normal) :keymaps 'minibuffer-mode-map
   "esc"    #'abort-minibuffers
   )
  (:states '(normal motion)
     :keymaps
     '(
       minibuffer-mode-map
       minibuffer-local-map
       minibuffer-local-ns-map
       minibuffer-local-completion-map
       minibuffer-local-must-match-map
       minibuffer-local-isearch-map
       )
   "esc"    #'abort-minibuffers
   )
  (:states '(normal)
     :keymaps 'evil-ex-search-keymap
     [escape] #'abort-recursive-edit
     (kbd "ESC") #'abort-recursive-edit
     (kbd "<escape>") #'abort-recursive-edit
     )
  :general
  (
   :states '(insert visual)
   :keymaps 'override
   "C-s" 'save-buffer
   )
  :general
  (
   :states '(insert)
   :keymaps 'override
   "C-s" 'save-buffer
   "C-v" 'evil-paste-before
   "C-z" 'evil-undo
   )
  :init
  ;; por alguna razon estas variables no funcionaban en caso de ser
  ;; definidas en custom
  (setq evil-want-Y-yank-to-eol t)
  (setq evil-search-module 'evil-search)
  :custom
  (evil-want-integration t) ;; This is optional since it's already set to t by default.
  (evil-want-keybinding nil) ;; para collection debe ser nil
  (evil-vsplit-window-right t) ;; like vim's 'splitright'
  (evil-split-window-below t) ;; like vim's 'splitbelow'
  (evil-move-beyond-eol t)
  (evil-auto-indent t)
  (evil-move-cursor-back nil)
  (evil-symbol-word-search t)
  (evil-indent-convert-tabs t)

  (evil-undo-system 'undo-fu)
  (evil-want-minibuffer t)
  (evil-echo-state nil)

  :config
  ;; para redefinir comandos evil-ex
  ;; (evil-ex-define-cmd "q" 'kill-this-buffer)

  (evil-mode 1)

  (evil-set-initial-state 'minibuffer-mode 'insert)
  (evil-set-initial-state 'minibuffer-inactive-mode 'emacs)

  (evil-define-key '(normal motion) 'global
    "j" #'evil-next-visual-line
    "k" #'evil-previous-visual-line)

  (let ((after-fn (lambda (&rest _) (recenter nil))))
    (advice-add 'evil-goto-line :after after-fn)
    (advice-add 'evil-goto-mark :after after-fn)
    (advice-add 'evil-goto-mark-line :after after-fn)
    (advice-add 'evil-window-vsplit :before after-fn)
    (advice-add 'evil-window-vsplit :after after-fn)
    (advice-add 'evil-window-split :before after-fn)
    (advice-add 'evil-window-split :after after-fn)
    )

  (defun close-except-last-window ()
    "Close all windows without removing them from buffer, except if only one is remaining, in which case the eyebrowse-config is closed."
    (interactive)
    (evil-force-normal-state)
    (if (one-window-p)
        (when (fboundp 'close-tab-configuration)
          (close-tab-configuration))
      (evil-quit)))

  ;; siempre antes de guardar ir a estado normal
  (advice-add #'save-buffer :before #'evil-force-normal-state)
  )

(use-package evil-terminal-cursor-changer
  :unless window-system
  :init
  (evil-terminal-cursor-changer-activate) ; or (etcc-on)
  :custom
  (evil-motion-state-cursor 'box)  ; █
  (evil-visual-state-cursor 'box)  ; █
  (evil-normal-state-cursor 'box)  ; █
  (evil-insert-state-cursor 'bar)  ; ⎸
  (evil-emacs-state-cursor  'hbar) ; _

  )

(use-package evil-nerd-commenter
  :after evil
  :bind ("M-/" . evilnc-comment-or-uncomment-lines))

(use-package evil-surround
  :after evil
  :defer 1
  :config
  (global-evil-surround-mode 1))

;; visual hints while editing
(use-package evil-goggles
  :demand t
  :after evil
  :custom
  (evil-goggles-duration 0.200) ;; default is 0.200
  :init
  (evil-goggles-mode)
  (evil-goggles-use-diff-faces)
  :custom-face
  (evil-goggles-change-face ((t (:inherit diff-removed))))
  (evil-goggles-delete-face ((t (:inherit diff-removed))))
  (evil-goggles-paste-face ((t (:inherit diff-added))))
  (evil-goggles-undo-redo-add-face ((t (:inherit diff-added))))
  (evil-goggles-undo-redo-change-face ((t (:inherit diff-changed))))
  (evil-goggles-undo-redo-remove-face ((t (:inherit diff-removed))))
  (evil-goggles-yank-face ((t (:inherit 'evil-goggles-record-macro-face))))
  )

(use-package evil-owl
  :disabled t
  :after evil
  :custom
  (evil-owl-max-string-length 500)
  :config
  (add-to-list 'display-buffer-alist
               '("*evil-owl*"
                 (display-buffer-in-side-window)
                 (side . bottom)
                 (window-height . 0.3)))
  :init
  (evil-owl-mode))

(use-package evil-collection
  :after evil
  :diminish
  :demand t
  :custom
  (warning-suppress-types '((evil-collection)))
  (evil-collection-setup-minibuffer nil)
  ;; RET submits in REPLs (eshell, agent-shell...) in insert and normal state.
  ;; Replaces the removed `evil-collection-repl-submit-state'.
  (evil-collection-binding-overrides
   '((repl-submit  :state (normal insert))
     (repl-newline :enabled nil)))
  ;; (evil-collection-unimpaired-mode -1)
  :general
  (
   :states '(normal motion override)
   "C-l" 'evil-window-right
   "C-h" 'evil-window-left
   "C-k" 'evil-window-up
   "C-j" 'evil-window-down
   )
  (
   :states '(normal)
   :keymaps 'evil-collection-magit-mode-map
   "C-l" 'evil-window-right
   "C-h" 'evil-window-left
   "C-k" 'evil-window-up
   "C-j" 'evil-window-down
   "M-j" 'magit-section-forward-sibling
   "M-k" 'magit-section-backward-sibling
   )
  (
   :states '(normal override)
   :keymaps 'evil-collection-pdf-mode-map
   "k" 'pdf-view-previous-line-or-previous-page
   "j" 'pdf-view-next-line-or-next-page
   "l" 'image-forward-hscroll
   "h" 'image-backward-hscroll
   (kbd "C-f") 'pdf-view-scroll-up-or-next-page
   (kbd "C-b") 'pdf-view-scroll-down-or-previous-page
   "gg" 'pdf-view-first-page
   "G" 'pdf-view-last-page
   "r" 'revert-buffer
   ":" 'evil-ex
   "/" 'isearch-forward
   )
  :config
  (let ((prevent-ec '(
                      company
                      racer
                      flycheck
                      flymake
                      robe
                      eglot
                      ;; compile
                      )))
    (dolist (pe prevent-ec)
      (setq evil-collection-mode-list (delete pe evil-collection-mode-list))
      )
    )

  (with-eval-after-load 'pdf-view
    (evil-define-key 'normal pdf-view-mode-map (kbd "k") 'pdf-view-previous-line-or-previous-page)
    (evil-define-key 'normal pdf-view-mode-map (kbd "j") 'pdf-view-next-line-or-next-page))

  (evil-collection-init)
  )

;;; evil.el ends here
