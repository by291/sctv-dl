import { sanitizeVideoFilename } from '@sctv/core';
import type { ProgrammeContent } from '@sctv/core';
import { Download, FileCode2, X } from 'lucide-react';
import { useEffect, useMemo, useRef, useState } from 'react';

import { programmeApi } from '../../services/api/programme-api.js';
import { Button } from '../../ui/Button.js';
import { appToaster } from '../../ui/Toaster.js';
import styles from './BatchActionPill.module.css';
import { triggerBrowserDownload } from './download-utils.js';

const BATCH_DOWNLOAD_INTERVAL_MS = 350;

/**
 * Props accepted by {@link BatchActionPill}.
 */
export interface BatchActionPillProps {
  /** Controls visibility; typically tied to `batchMode`. */
  visible: boolean;
  /** Currently selected playable episodes or clips. */
  items: readonly ProgrammeContent[];
  /** Active broadcast date (`YYYY-MM-DD`) passed into `sanitizeVideoFilename`. */
  broadcastDate: string | null;
  /** Opens the `ExportCommandsDialog` for the current selection. */
  onExport: (items: ProgrammeContent[]) => void;
  /** Exits batch selection mode and clears selected IDs. */
  onExit: () => void;
  /** Optional download URL builder override (defaults to `programmeApi.buildVideoDownloadUrl`). */
  downloadUrlBuilder?: ((videoUrl: string, filename: string) => string) | undefined;
}

/**
 * Centered floating glass pill shown while batch-selecting episodes.
 * Spaces sequential browser downloads 350ms apart so browsers do not drop or
 * coalesce simultaneous attachment downloads.
 */
export function BatchActionPill({
  visible,
  items,
  broadcastDate,
  onExport,
  onExit,
  downloadUrlBuilder = (url, filename) =>
    programmeApi.buildVideoDownloadUrl(url, filename),
}: BatchActionPillProps) {
  const timerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const [downloadingIndex, setDownloadingIndex] = useState<number | null>(null);
  const [downloadingTotal, setDownloadingTotal] = useState<number>(0);

  const downloadableItems = useMemo(
    () => items.filter((item) => item.playable && item.videoUrl !== null),
    [items],
  );

  // Cancel any pending paced download timer on unmount or when hiding the pill.
  useEffect(() => {
    return () => {
      if (timerRef.current !== null) {
        clearTimeout(timerRef.current);
        timerRef.current = null;
      }
    };
  }, []);

  useEffect(() => {
    if (!visible || downloadableItems.length === 0) {
      if (timerRef.current !== null) {
        clearTimeout(timerRef.current);
        timerRef.current = null;
      }
      setDownloadingIndex(null);
      setDownloadingTotal(0);
    }
  }, [visible, downloadableItems.length]);

  if (!visible || downloadableItems.length === 0) {
    return null;
  }

  const isDownloading = downloadingIndex !== null;

  const handleStartSequentialDownload = () => {
    if (isDownloading || downloadableItems.length === 0) {
      return;
    }

    const queue = downloadableItems.map((item) => {
      const filename = sanitizeVideoFilename(item.title, broadcastDate);
      return {
        filename,
        url: downloadUrlBuilder(item.videoUrl!, filename),
      };
    });

    setDownloadingTotal(queue.length);

    const dispatchNext = (index: number) => {
      const entry = queue[index];
      if (!entry) {
        timerRef.current = null;
        setDownloadingIndex(null);
        setDownloadingTotal(0);
        appToaster.create({
          type: 'success',
          title: `已发起 ${queue.length} 个视频下载`,
          description: '若浏览器拦截多个下载，请在地址栏允许此站点的多文件下载。',
        });
        return;
      }

      setDownloadingIndex(index + 1);
      triggerBrowserDownload(entry.url, entry.filename);

      if (index + 1 < queue.length) {
        timerRef.current = setTimeout(
          () => dispatchNext(index + 1),
          BATCH_DOWNLOAD_INTERVAL_MS,
        );
      } else {
        timerRef.current = null;
        setDownloadingIndex(null);
        setDownloadingTotal(0);
        appToaster.create({
          type: 'success',
          title: `已发起 ${queue.length} 个视频下载`,
        });
      }
    };

    dispatchNext(0);
  };

  return (
    <div
      className={styles.wrapper}
      role="region"
      aria-label="批量下载操作栏"
    >
      <div className={styles.pill}>
        <span className={styles.countBadge}>
          已选 {downloadableItems.length} 项
        </span>

        <div className={styles.divider} aria-hidden="true" />

        <Button
          variant="primary"
          size="sm"
          pill
          loading={isDownloading}
          leftIcon={<Download size={14} aria-hidden="true" />}
          onClick={handleStartSequentialDownload}
        >
          {isDownloading
            ? `下载中 ${downloadingIndex}/${downloadingTotal}`
            : '逐个下载'}
        </Button>

        <Button
          variant="secondary"
          size="sm"
          pill
          leftIcon={<FileCode2 size={14} aria-hidden="true" />}
          onClick={() => onExport([...downloadableItems])}
        >
          导出 aria2c / curl
        </Button>

        <Button
          variant="ghost"
          size="sm"
          pill
          leftIcon={<X size={14} aria-hidden="true" />}
          onClick={onExit}
        >
          退出
        </Button>
      </div>
    </div>
  );
}
