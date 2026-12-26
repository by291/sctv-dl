import { Combobox, createListCollection } from '@ark-ui/react/combobox';
import { Dialog } from '@ark-ui/react/dialog';
import { Portal } from '@ark-ui/react/portal';
import type { Programme } from '@sctv/core';
import { Calendar, CornerDownLeft, Search, X } from 'lucide-react';
import { useDeferredValue, useEffect, useMemo, useRef, useState } from 'react';
import type { KeyboardEvent, RefObject } from 'react';
import { useNavigate } from 'react-router';

import { useBookmarksStore } from '@/stores/bookmarks-store';
import { useFavoritesStore } from '@/stores/favorites-store';
import { useHistoryStore } from '@/stores/history-store';
import { useOverlayStore } from '@/stores/overlay-store';
import { useWatchContextStore } from '@/stores/watch-context-store';
import { Badge } from '@/ui/Badge';
import { CoverImage } from '@/ui/CoverImage';
import { IconButton } from '@/ui/IconButton';
import { buildQuickJumpGroups } from './quick-jump-engine';
import type { QuickJumpItem } from './quick-jump-engine';
import styles from './QuickJumpDialog.module.css';

export interface QuickJumpDialogProps {
  /** Full programme catalogue loaded in `RootLayout`. */
  programmes: readonly Programme[];
}

interface QuickJumpDialogBodyProps {
  programmes: readonly Programme[];
  inputRef: RefObject<HTMLInputElement | null>;
  onClose: () => void;
  onHasQueryChange: (hasQuery: boolean) => void;
}

/**
 * Mounted exclusively inside `<Dialog.Content>` while Quick Jump is open so
 * closed dialogs hold zero Zustand store subscriptions. Uses Ark UI `Combobox`
 * to handle `aria-activedescendant`, Arrow navigation, disabled-row skipping,
 * and automatic scroll-into-view.
 */
function QuickJumpDialogBody({
  programmes,
  inputRef,
  onClose,
  onHasQueryChange,
}: QuickJumpDialogBodyProps) {
  const navigate = useNavigate();

  const pinnedIds = useFavoritesStore((state) => state.ids);
  const savedVideos = useBookmarksStore((state) => state.entries);
  const historyEntries = useHistoryStore((state) => state.entries);
  const watchContext = useWatchContextStore((state) => state.context);

  const [query, setQuery] = useState('');
  const deferredQuery = useDeferredValue(query);

  useEffect(() => {
    onHasQueryChange(query.length > 0);
  }, [query.length, onHasQueryChange]);

  useEffect(() => {
    return () => {
      onHasQueryChange(false);
    };
  }, [onHasQueryChange]);

  const groups = useMemo(
    () =>
      buildQuickJumpGroups({
        query: deferredQuery,
        programmes,
        pinnedIds,
        savedVideos,
        historyEntries,
        watchContext,
      }),
    [deferredQuery, programmes, pinnedIds, savedVideos, historyEntries, watchContext],
  );

  const flatItems = useMemo(() => groups.flatMap((group) => group.items), [groups]);

  const firstEnabledId = useMemo(
    () => flatItems.find((item) => !item.disabled)?.id ?? null,
    [flatItems],
  );

  const [highlightedValue, setHighlightedValue] = useState<string | null>(firstEnabledId);

  // Derive active highlight against the live filtered item set so changing
  // queries immediately highlights the first enabled result without effects.
  const activeHighlightedValue = useMemo(() => {
    if (
      highlightedValue !== null &&
      flatItems.some((item) => item.id === highlightedValue && !item.disabled)
    ) {
      return highlightedValue;
    }

    return firstEnabledId;
  }, [highlightedValue, flatItems, firstEnabledId]);

  const collection = useMemo(
    () =>
      createListCollection<QuickJumpItem>({
        items: flatItems,
        itemToValue: (item) => item.id,
        itemToString: (item) => item.title,
        isItemDisabled: (item) => item.disabled,
      }),
    [flatItems],
  );

  const activateItem = (item: QuickJumpItem | undefined) => {
    if (!item || item.disabled) {
      return;
    }

    void navigate(item.to);
    onClose();
  };

  const handleInputKeyDown = (event: KeyboardEvent<HTMLInputElement>) => {
    // First Escape clears a non-empty query; second Escape closes via Ark UI Dialog.
    if (event.key === 'Escape' && query.length > 0) {
      event.preventDefault();
      event.stopPropagation();
      setQuery('');
    }
  };

  return (
    <>
      <Dialog.Title className={styles.srOnly}>快速跳转搜索</Dialog.Title>

      <Combobox.Root
        collection={collection}
        open
        closeOnSelect={false}
        loopFocus
        selectionBehavior="clear"
        inputValue={query}
        highlightedValue={activeHighlightedValue}
        onHighlightChange={(details) => setHighlightedValue(details.highlightedValue)}
        onInputValueChange={(details) => {
          if (details.reason === 'input-change') {
            setQuery(details.inputValue);
            setHighlightedValue(null);
          }
        }}
        onValueChange={(details) => {
          const picked = details.items[0];
          activateItem(picked);
        }}
        className={styles.comboboxRoot}
      >
        <Combobox.Control className={styles.inputRow}>
          <Search size={18} className={styles.searchIcon} aria-hidden="true" />

          <Combobox.Input
            ref={inputRef}
            aria-label="快速跳转搜索"
            placeholder="搜索节目、视频或日期…"
            autoComplete="off"
            spellCheck={false}
            className={styles.input}
            onKeyDown={handleInputKeyDown}
          />

          {query.length > 0 && (
            <IconButton
              size="sm"
              aria-label="清空搜索"
              onMouseDown={(event) => event.preventDefault()}
              onClick={() => {
                setQuery('');
                setHighlightedValue(null);
                inputRef.current?.focus();
              }}
            >
              <X size={14} aria-hidden="true" />
            </IconButton>
          )}
        </Combobox.Control>

        <Combobox.Content className={styles.body} aria-label="搜索结果" hidden={false}>
          {groups.length === 0 ? (
            <div className={styles.emptyState}>
              <p className={styles.emptyTitle}>无匹配结果</p>
            </div>
          ) : (
            groups.map((group) => (
              <Combobox.ItemGroup key={group.id} className={styles.group}>
                <Combobox.ItemGroupLabel className={styles.groupHeader}>
                  {group.label}
                </Combobox.ItemGroupLabel>

                {group.items.map((item) => (
                  <Combobox.Item key={item.id} item={item} className={styles.option}>
                    {item.kind === 'date-jump' ? (
                      <span className={styles.dateIconTile} aria-hidden="true">
                        <Calendar size={17} />
                      </span>
                    ) : (
                      <span
                        className={
                          item.kind === 'programme' ? styles.programmeThumb : styles.clipThumb
                        }
                      >
                        <CoverImage src={item.coverUrl} title={item.title} radius="none" />
                      </span>
                    )}

                    <div className={styles.optionMeta}>
                      <Combobox.ItemText className={styles.optionTitle}>
                        {item.title}
                      </Combobox.ItemText>
                      {item.subtitle && (
                        <span className={styles.optionSubtitle}>{item.subtitle}</span>
                      )}
                    </div>

                    <div className={styles.optionTrailing}>
                      {item.badge && <Badge tone={item.badgeTone ?? 'neutral'}>{item.badge}</Badge>}
                      {!item.disabled && (
                        <CornerDownLeft
                          size={14}
                          className={styles.returnHint}
                          aria-hidden="true"
                        />
                      )}
                    </div>
                  </Combobox.Item>
                ))}
              </Combobox.ItemGroup>
            ))
          )}
        </Combobox.Content>
      </Combobox.Root>
    </>
  );
}

/**
 * Centered desktop-grade Command Palette (`⌘K` / `/`) built on Ark UI
 * `Dialog` + `Combobox` for deterministic date jumping, pinyin programme
 * switching, active edition clip filtering, and bookmark/history resumption.
 */
export function QuickJumpDialog({ programmes }: QuickJumpDialogProps) {
  const isOpen = useOverlayStore((state) => state.activeOverlay === 'search');
  const close = useOverlayStore((state) => state.close);

  const inputRef = useRef<HTMLInputElement | null>(null);
  const [hasQuery, setHasQuery] = useState(false);

  return (
    <Dialog.Root
      open={isOpen}
      onOpenChange={(details) => {
        if (!details.open) {
          close();
        }
      }}
      closeOnEscape={!hasQuery}
      initialFocusEl={() => inputRef.current}
      lazyMount
      unmountOnExit
    >
      <Portal>
        <Dialog.Backdrop className={styles.backdrop} />
        <Dialog.Positioner className={styles.positioner}>
          <Dialog.Content className={styles.panel}>
            <QuickJumpDialogBody
              programmes={programmes}
              inputRef={inputRef}
              onClose={close}
              onHasQueryChange={setHasQuery}
            />
          </Dialog.Content>
        </Dialog.Positioner>
      </Portal>
    </Dialog.Root>
  );
}
