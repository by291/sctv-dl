import { useEffect, useRef } from 'react';
import { tinykeys } from 'tinykeys';
import type { KeybindingsMap } from 'tinykeys';

/**
 * Returns `true` when keyboard input targets a form control or editable region
 * so global shortcuts never intercept normal typing or selection changes.
 */
export function isEditableTarget(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) {
    return false;
  }

  const { tagName } = target;

  if (tagName === 'INPUT' || tagName === 'TEXTAREA' || tagName === 'SELECT') {
    return true;
  }

  if (target.isContentEditable) {
    return true;
  }

  // Fallback for `contenteditable` attribute values (also covers jsdom, which
  // does not implement `HTMLElement.prototype.isContentEditable`).
  const attr = target.getAttribute('contenteditable');

  if (attr === 'false') {
    return false;
  }

  if (attr === '' || attr === 'true' || attr === 'plaintext-only') {
    return true;
  }

  return (
    target.closest(
      '[contenteditable=""], [contenteditable="true"], [contenteditable="plaintext-only"]',
    ) !== null
  );
}

/**
 * Returns `true` for interactive elements where the browser already binds
 * `Space` to click/activate the control, avoiding double-toggling playback.
 */
export function isSpaceInteractiveTarget(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) {
    return false;
  }

  const { tagName } = target;

  if (tagName === 'BUTTON' || tagName === 'A' || tagName === 'SUMMARY') {
    return true;
  }

  const role = target.getAttribute('role');
  return role === 'button' || role === 'link' || role === 'tab' || role === 'checkbox';
}

export interface ShortcutBinding {
  handler: (event: KeyboardEvent) => void;
  /** When true, fires even if focus is inside an input/editable field (e.g. `$mod+k`). */
  allowInEditable?: boolean | undefined;
  /** When true, skips firing if the target handles Space natively (buttons/links). */
  ignoreInteractiveSpace?: boolean | undefined;
}

/**
 * Registers declarative keyboard shortcuts on `window` via `tinykeys`, keeping
 * latest handlers in a ref so the listener binds only when `enabled` changes.
 */
export function useShortcuts(
  bindings: Record<string, ShortcutBinding | null | undefined>,
  enabled = true,
): void {
  const bindingsRef = useRef(bindings);

  useEffect(() => {
    bindingsRef.current = bindings;
  }, [bindings]);

  // Extract a stable signature of active key chords so tinykeys re-binds only
  // when the chord set or `enabled` flag changes.
  const chordSignature = Object.keys(bindings).join('\0');

  useEffect(() => {
    if (!enabled) {
      return;
    }

    const chords = chordSignature.split('\0').filter(Boolean);
    const keyMap: KeybindingsMap = {};

    for (const chord of chords) {
      keyMap[chord] = (event: KeyboardEvent) => {
        if (event.defaultPrevented) {
          return;
        }

        const binding = bindingsRef.current[chord];

        if (!binding) {
          return;
        }

        if (!binding.allowInEditable && isEditableTarget(event.target)) {
          return;
        }

        if (binding.ignoreInteractiveSpace && isSpaceInteractiveTarget(event.target)) {
          return;
        }

        binding.handler(event);
      };
    }

    return tinykeys(window, keyMap, {
      // tinykeys v4 ignores events from inputs/textareas/contenteditable by
      // default before invoking handlers, which would block `allowInEditable`
      // bindings such as `$mod+k` while Quick Jump's input is focused.
      // Let `useShortcuts` enforce per-binding `isEditableTarget` instead.
      ignore: (event) => event.repeat || event.isComposing,
    });
  }, [enabled, chordSignature]);
}
