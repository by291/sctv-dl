import { Dialog } from '@ark-ui/react/dialog';
import { Portal } from '@ark-ui/react/portal';
import { useQueryClient } from '@tanstack/react-query';
import type { BroadcastDate, Programme, ProgrammeContent } from '@sctv/core';
import clsx from 'clsx';
import { Calendar, CornerDownLeft, Search, X } from 'lucide-react';
import {
  useCallback,
  useDeferredValue,
  useEffect,
  useId,
  useMemo,
  useRef,
  useState,
} from 'react';
import type { KeyboardEvent, RefObject } from 'react';

import { programmeKeys } from '../../services/api/programme-queries.js';
import { useFavoritesStore } from '../../services/storage/favorites-store.js';
import { useSavedVideosStore } from '../../services/storage/saved-videos-store.js';
import type { SavedVideoEntry } from '../../services/storage/saved-videos-store.js';
import { useWatchHistoryStore } from '../../services/storage/watch-history-store.js';
import type { WatchHistoryEntry } from '../../services/storage/watch-history-store.js';
import { CoverImage } from '../../ui/CoverImage.js';
import {
  buildQuickJumpGroups,
  type ActiveWatchContext,
  type CachedSearchClip,
  type QuickJumpAction,
  type QuickJumpItem,
} from './quick-jump-engine.js';
import { useWatchContextStore } from './watch-context-store.js';
import styles from './QuickJumpDialog.module.css';

/**
 * Props accepted by {@link QuickJumpDialog}.
 */
export interface QuickJumpDialogProps {
  /** Controls modal visibility. */
  open: boolean;
  /** Fired when Ark UI or user actions open/close the palette. */
  onOpenChange: (open: boolean) => void;
  /** Full programme catalogue loaded at app level. */
  programmes: readonly Programme[];
  /**
   * Optional WatchView context override for isolated tests. When omitted, the
   * open dialog body subscribes to {@link useWatchContextStore} on demand.
   */
  watchContext?: ActiveWatchContext | null | undefined;
  /** Invoked when the user activates a selectable Quick Jump result. */
  onSelectAction: (action: QuickJumpAction) => void;
  /** Optional pinned IDs override for isolated tests (defaults to `useFavoritesStore`). */
  pinnedIds?: readonly string[] | undefined;
  /** Optional saved videos override for isolated tests (defaults to `useSavedVideosStore`). */
  savedVideos?: readonly SavedVideoEntry[] | undefined;
  /** Optional watch history override for isolated tests (defaults to `useWatchHistoryStore`). */
  historyEntries?: readonly WatchHistoryEntry[] | undefined;
}

/**
 * Collects already-cached broadcast clips from TanStack Query without firing
 * any network requests, pairing each edition with its cached broadcast date.
 */
function readCachedClipsFromQueryClient(
  queryClient: ReturnType<typeof useQueryClient>,
  programmes: readonly Programme[],
): CachedSearchClip[] {
  const cachedContentQueries = queryClient.getQueriesData<ProgrammeContent[]>({
    queryKey: programmeKeys.contentsRoot,
  });

  if (cachedContentQueries.length === 0) {
    return [];
  }

  const programmeNameById = new Map<string, string>();
  for (const programme of programmes) {
    programmeNameById.set(programme.id, programme.name);
  }

  // Collect only the `(programmeId, dateId)` pairs present in cached contents so
  // we avoid allocating a full 3,400+ entry Map per programme archive.
  const neededDateIdsByProgramme = new Map<string, Set<string>>();
  for (const [queryKey, data] of cachedContentQueries) {
    if (
      !Array.isArray(data) ||
      typeof queryKey[1] !== 'string' ||
      typeof queryKey[2] !== 'string'
    ) {
      continue;
    }

    let set = neededDateIdsByProgramme.get(queryKey[1]);
    if (!set) {
      set = new Set<string>();
      neededDateIdsByProgramme.set(queryKey[1], set);
    }
    set.add(queryKey[2]);
  }

  const dateLabelMap = new Map<string, string>();
  const cachedDateQueries = queryClient.getQueriesData<BroadcastDate[]>({
    queryKey: programmeKeys.datesRoot,
  });

  for (const [queryKey, data] of cachedDateQueries) {
    if (!Array.isArray(data) || typeof queryKey[1] !== 'string') {
      continue;
    }

    const programmeId = queryKey[1];
    const needed = neededDateIdsByProgramme.get(programmeId);
    if (!needed || needed.size === 0) {
      continue;
    }

    for (const entry of data) {
      if (entry?.id && entry.date && needed.delete(entry.id)) {
        dateLabelMap.set(`${programmeId}:${entry.id}`, entry.date);
        // Stop scanning the remaining 3,400+ archive rows as soon as every
        // cached edition's date label for this programme has been resolved.
        if (needed.size === 0) {
          break;
        }
      }
    }
  }

  const clips: CachedSearchClip[] = [];
  const seenKeys = new Set<string>();

  for (const [queryKey, data] of cachedContentQueries) {
    if (
      !Array.isArray(data) ||
      typeof queryKey[1] !== 'string' ||
      typeof queryKey[2] !== 'string'
    ) {
      continue;
    }

    const programmeId = queryKey[1];
    const dateId = queryKey[2];
    const programmeName =
      programmeNameById.get(programmeId) ?? `节目 #${programmeId}`;
    const broadcastDate = dateLabelMap.get(`${programmeId}:${dateId}`) ?? null;

    for (const content of data) {
      const dedupeKey = `${programmeId}:${dateId}:${content.id}`;
      if (seenKeys.has(dedupeKey)) {
        continue;
      }

      seenKeys.add(dedupeKey);
      clips.push({
        programmeId,
        programmeName,
        dateId,
        broadcastDate,
        content,
      });
    }
  }

  return clips;
}

/**
 * Finds the next enabled item index wrapping around the flattened list,
 * returning `-1` when no selectable items exist.
 */
function findNextEnabledIndex(
  items: readonly QuickJumpItem[],
  startIndex: number,
  step: 1 | -1,
): number {
  const count = items.length;
  if (count === 0) {
    return -1;
  }

  for (let offset = 1; offset <= count; offset += 1) {
    const candidate = (startIndex + step * offset + count) % count;
    if (!items[candidate]?.disabled) {
      return candidate;
    }
  }

  return -1;
}

interface QuickJumpDialogBodyProps extends QuickJumpDialogProps {
  inputRef: RefObject<HTMLInputElement | null>;
  onHasQueryChange: (hasQuery: boolean) => void;
}

/**
 * Mounted exclusively inside `<Dialog.Content>` while the palette is open so
 * closing Quick Jump unsubscribes all Zustand stores (`useWatchHistoryStore`,
 * `useSavedVideosStore`, `useFavoritesStore`, `useWatchContextStore`) and
 * avoids doing any work during background 4-second playback ticks.
 */
function QuickJumpDialogBody({
  open,
  onOpenChange,
  programmes,
  watchContext: watchContextProp,
  onSelectAction,
  pinnedIds: pinnedIdsProp,
  savedVideos: savedVideosProp,
  historyEntries: historyEntriesProp,
  inputRef,
  onHasQueryChange,
}: QuickJumpDialogBodyProps) {
  const queryClient = useQueryClient();
  const listboxId = useId();
  const optionRefs = useRef<Map<string, HTMLDivElement>>(new Map());

  // Select stable store references under React 19 + Zustand v5.
  const storePinnedIds = useFavoritesStore((state) => state.ids);
  const storeSavedVideos = useSavedVideosStore((state) => state.entries);
  const storeHistoryEntries = useWatchHistoryStore((state) => state.entries);
  const storeWatchContext = useWatchContextStore((state) => state.context);

  const pinnedIds = pinnedIdsProp ?? storePinnedIds;
  const savedVideos = savedVideosProp ?? storeSavedVideos;
  const historyEntries = historyEntriesProp ?? storeHistoryEntries;
  const watchContext =
    watchContextProp !== undefined ? watchContextProp : storeWatchContext;

  const [query, setQuery] = useState<string>('');
  const [activeIndex, setActiveIndex] = useState<number>(0);
  const keyboardNavRef = useRef<boolean>(false);

  // Defer scoring behind React concurrent transitions so fast typing stays
  // responsive while large saved/history/clip lists re-rank in the background.
  const deferredQuery = useDeferredValue(query);

  useEffect(() => {
    onHasQueryChange(query.length > 0);
  }, [query.length, onHasQueryChange]);

  useEffect(() => {
    return () => {
      onHasQueryChange(false);
    };
  }, [onHasQueryChange]);

  // Defer scanning TanStack Query's cached clips until the user actually enters
  // a search query so the initial `⌘K` open frame does zero extra cache work.
  const hasSearchText = deferredQuery.trim().length > 0;
  const cachedClips = useMemo(
    () =>
      hasSearchText
        ? readCachedClipsFromQueryClient(queryClient, programmes)
        : [],
    [hasSearchText, queryClient, programmes],
  );

  const groups = useMemo(
    () =>
      buildQuickJumpGroups({
        query: deferredQuery,
        programmes,
        pinnedIds,
        savedVideos,
        historyEntries,
        cachedClips,
        watchContext,
      }),
    [
      deferredQuery,
      programmes,
      pinnedIds,
      savedVideos,
      historyEntries,
      cachedClips,
      watchContext,
    ],
  );

  const flatItems = useMemo(
    () => groups.flatMap((group) => group.items),
    [groups],
  );

  // Resolve a valid enabled active index whenever results change.
  const resolvedActiveIndex = useMemo(() => {
    if (flatItems.length === 0) {
      return -1;
    }

    const current = flatItems[activeIndex];
    if (current && !current.disabled) {
      return activeIndex;
    }

    return flatItems.findIndex((item) => !item.disabled);
  }, [flatItems, activeIndex]);

  const activeItem =
    resolvedActiveIndex >= 0 ? (flatItems[resolvedActiveIndex] ?? null) : null;

  // Keep the highlighted option scrolled into view during keyboard navigation
  // without forcing a synchronous layout reflow on the initial open frame.
  useEffect(() => {
    if (!open || !activeItem || !keyboardNavRef.current) {
      return;
    }

    keyboardNavRef.current = false;
    const node = optionRefs.current.get(activeItem.id);
    if (node && typeof node.scrollIntoView === 'function') {
      node.scrollIntoView({ block: 'nearest' });
    }
  }, [open, activeItem]);

  const activateItem = useCallback(
    (item: QuickJumpItem) => {
      if (item.disabled) {
        return;
      }

      onSelectAction(item.action);
      onOpenChange(false);
    },
    [onSelectAction, onOpenChange],
  );

  const handleQueryChange = (nextValue: string) => {
    setQuery(nextValue);
    setActiveIndex(0);
  };

  const handleInputKeyDown = (event: KeyboardEvent<HTMLInputElement>) => {
    if (event.key === 'ArrowDown') {
      event.preventDefault();
      const baseIndex = resolvedActiveIndex >= 0 ? resolvedActiveIndex : -1;
      const nextIndex = findNextEnabledIndex(flatItems, baseIndex, 1);
      if (nextIndex !== -1) {
        keyboardNavRef.current = true;
        setActiveIndex(nextIndex);
      }
      return;
    }

    if (event.key === 'ArrowUp') {
      event.preventDefault();
      const baseIndex = resolvedActiveIndex >= 0 ? resolvedActiveIndex : 0;
      const prevIndex = findNextEnabledIndex(flatItems, baseIndex, -1);
      if (prevIndex !== -1) {
        keyboardNavRef.current = true;
        setActiveIndex(prevIndex);
      }
      return;
    }

    if (event.key === 'Enter') {
      if (activeItem && !activeItem.disabled) {
        event.preventDefault();
        activateItem(activeItem);
      }
      return;
    }

    if (event.key === 'Escape' && query.length > 0) {
      // First Escape clears a non-empty query; second Escape closes via Ark UI.
      event.preventDefault();
      event.stopPropagation();
      setQuery('');
      setActiveIndex(0);
    }
  };

  let runningFlatIndex = 0;

  return (
    <>
      <Dialog.Title className={styles.srOnly}>快速跳转搜索</Dialog.Title>

      <div className={styles.inputRow}>
        <Search size={18} className={styles.searchIcon} aria-hidden="true" />

        <input
          ref={inputRef}
          type="text"
          role="combobox"
          aria-expanded={open}
          aria-controls={listboxId}
          aria-autocomplete="list"
          aria-activedescendant={
            activeItem ? `${listboxId}-${activeItem.id}` : undefined
          }
          aria-label="快速跳转搜索"
          value={query}
          onChange={(event) => handleQueryChange(event.target.value)}
          onKeyDown={handleInputKeyDown}
          placeholder="搜索节目、视频或日期…"
          autoComplete="off"
          spellCheck={false}
          className={styles.input}
        />

        {query.length > 0 && (
          <button
            type="button"
            className={styles.clearButton}
            onMouseDown={(event) => event.preventDefault()}
            onClick={() => {
              setQuery('');
              setActiveIndex(0);
              inputRef.current?.focus();
            }}
            aria-label="清空搜索"
          >
            <X size={14} aria-hidden="true" />
          </button>
        )}
      </div>

      <div
        id={listboxId}
        role="listbox"
        aria-label="搜索结果"
        className={styles.body}
      >
        {groups.length === 0 ? (
          <div className={styles.emptyState}>
            <p className={styles.emptyTitle}>无匹配结果</p>
          </div>
        ) : (
          groups.map((group) => (
            <div
              key={group.id}
              role="group"
              aria-label={group.label}
              className={styles.group}
            >
              <div className={styles.groupHeader} aria-hidden="true">
                {group.label}
              </div>

              {group.items.map((item) => {
                const itemIndex = runningFlatIndex;
                runningFlatIndex += 1;
                const isActive = itemIndex === resolvedActiveIndex;
                const optionDomId = `${listboxId}-${item.id}`;

                const rowClasses = clsx(
                  styles.option,
                  isActive && styles.optionActive,
                  item.disabled && styles.optionDisabled,
                );

                const badgeClasses = clsx(
                  styles.badge,
                  item.badgeTone === 'accent'
                    ? styles.badgeAccent
                    : item.badgeTone === 'muted'
                      ? styles.badgeMuted
                      : styles.badgeNeutral,
                );

                return (
                  <div
                    key={item.id}
                    id={optionDomId}
                    ref={(node) => {
                      if (node) {
                        optionRefs.current.set(item.id, node);
                      } else {
                        optionRefs.current.delete(item.id);
                      }
                    }}
                    role="option"
                    aria-selected={isActive}
                    aria-disabled={item.disabled || undefined}
                    className={rowClasses}
                    onPointerMove={() => {
                      if (!item.disabled && activeIndex !== itemIndex) {
                        setActiveIndex(itemIndex);
                      }
                    }}
                    onMouseDown={(event) => {
                      // Keep focus inside the combobox input while clicking an option.
                      event.preventDefault();
                    }}
                    onClick={() => activateItem(item)}
                  >
                    {item.kind === 'date-jump' ? (
                      <span
                        className={styles.dateIconTile}
                        aria-hidden="true"
                      >
                        <Calendar size={17} />
                      </span>
                    ) : (
                      <span
                        className={
                          item.kind === 'programme'
                            ? styles.programmeThumb
                            : styles.clipThumb
                        }
                      >
                        <CoverImage
                          src={item.coverUrl}
                          title={item.title}
                          radius="none"
                        />
                      </span>
                    )}

                    <div className={styles.optionMeta}>
                      <span className={styles.optionTitle}>{item.title}</span>
                      {item.subtitle && (
                        <span className={styles.optionSubtitle}>
                          {item.subtitle}
                        </span>
                      )}
                    </div>

                    <div className={styles.optionTrailing}>
                      {item.badge && (
                        <span className={badgeClasses}>{item.badge}</span>
                      )}
                      {isActive && !item.disabled && (
                        <CornerDownLeft
                          size={14}
                          className={styles.returnHint}
                          aria-hidden="true"
                        />
                      )}
                    </div>
                  </div>
                );
              })}
            </div>
          ))
        )}
      </div>
    </>
  );
}

/**
 * Centered desktop-grade Command Palette (`⌘K` / `/`) built on Ark UI `Dialog`
 * for instant date jumping, pinyin programme switching, current-edition clip
 * filtering, and watch-history resumption without interrupting active playback.
 */
export function QuickJumpDialog(props: QuickJumpDialogProps) {
  const { open, onOpenChange } = props;
  const inputRef = useRef<HTMLInputElement | null>(null);
  const [hasQuery, setHasQuery] = useState<boolean>(false);

  return (
    <Dialog.Root
      open={open}
      onOpenChange={(details) => onOpenChange(details.open)}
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
              {...props}
              inputRef={inputRef}
              onHasQueryChange={setHasQuery}
            />
          </Dialog.Content>
        </Dialog.Positioner>
      </Portal>
    </Dialog.Root>
  );
}
