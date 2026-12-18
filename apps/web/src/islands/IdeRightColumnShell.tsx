import * as Schema from "effect/Schema";
import { useGT } from "gt-react";
import {
  type CSSProperties,
  type PointerEvent as ReactPointerEvent,
  type ReactNode,
  useRef,
  useState,
} from "react";

import { RightPanelResizeHandle } from "~/components/preview/RightPanelResizeHandle";
import { getLocalStorageItem, setLocalStorageItem } from "~/hooks/useLocalStorage";
import { RESIZABLE_WIDTH_PROPERTY, useResizableWidth } from "~/hooks/useResizableWidth";
import { observeResize } from "~/lib/observeResize";
import { cn } from "~/lib/utils";

const RIGHT_COLUMN_WIDTH_STORAGE_KEY = "t3code:ide-right-column-width:v1";
const OTHERS_HEIGHT_STORAGE_KEY = "t3code:ide-others-height:v1";
const RIGHT_COLUMN_DEFAULT_WIDTH = 440;
const RIGHT_COLUMN_MIN_WIDTH = 320;
const CENTER_CODE_MIN_WIDTH = 420;
const OTHERS_DEFAULT_HEIGHT = 320;
const OTHERS_MIN_HEIGHT = 180;
const CHAT_MIN_HEIGHT = 220;

function readInitialOthersHeight(): number {
  try {
    const stored = getLocalStorageItem(OTHERS_HEIGHT_STORAGE_KEY, Schema.Finite);
    if (stored !== null && Number.isFinite(stored) && stored >= OTHERS_MIN_HEIGHT) {
      return Math.round(stored);
    }
  } catch {
    // Ignore storage failures.
  }
  return OTHERS_DEFAULT_HEIGHT;
}

export interface IdeRightColumnShellProps {
  readonly workspaceLayoutElement: HTMLElement | null;
  readonly showOthers: boolean;
  readonly othersMaximized: boolean;
  readonly chatSlot: ReactNode;
  readonly othersSlot: ReactNode;
}

export function IdeRightColumnShell(props: IdeRightColumnShellProps) {
  const gt = useGT();
  const [maxWidth, setMaxWidth] = useState(720);
  const columnRef = useRef<HTMLDivElement | null>(null);
  const [othersHeight, setOthersHeight] = useState(readInitialOthersHeight);
  const dragStateRef = useRef<{ startY: number; startHeight: number; maxHeight: number } | null>(
    null,
  );

  const { width, setWidth, handlers } = useResizableWidth({
    storageKey: RIGHT_COLUMN_WIDTH_STORAGE_KEY,
    defaultWidth: RIGHT_COLUMN_DEFAULT_WIDTH,
    minWidth: RIGHT_COLUMN_MIN_WIDTH,
    maxWidth,
    edge: "left",
  });

  const attachColumnRef = (node: HTMLDivElement | null) => {
    columnRef.current = node;
    const container = props.workspaceLayoutElement ?? node?.parentElement ?? null;
    if (!container) return;
    const updateMaxWidth = () => {
      const nextMax = Math.max(
        RIGHT_COLUMN_MIN_WIDTH,
        Math.min(
          Math.floor(container.clientWidth * 0.6),
          container.clientWidth - CENTER_CODE_MIN_WIDTH,
        ),
      );
      setMaxWidth(nextMax);
    };
    updateMaxWidth();
    return observeResize(container, updateMaxWidth);
  };

  const handleOthersResizeDown = (event: ReactPointerEvent<HTMLDivElement>) => {
    if (event.button !== 0) return;
    const columnHeight = columnRef.current?.clientHeight ?? window.innerHeight;
    const maxOthersHeight = Math.max(OTHERS_MIN_HEIGHT, columnHeight - CHAT_MIN_HEIGHT);
    dragStateRef.current = {
      startY: event.clientY,
      startHeight: othersHeight,
      maxHeight: maxOthersHeight,
    };
    event.currentTarget.setPointerCapture(event.pointerId);
    event.preventDefault();
  };

  const handleOthersResizeMove = (event: ReactPointerEvent<HTMLDivElement>) => {
    const drag = dragStateRef.current;
    if (!drag) return;
    const deltaY = drag.startY - event.clientY;
    const next = Math.min(
      Math.max(Math.round(drag.startHeight + deltaY), OTHERS_MIN_HEIGHT),
      drag.maxHeight,
    );
    setOthersHeight(next);
  };

  const handleOthersResizeEnd = (event: ReactPointerEvent<HTMLDivElement>) => {
    const drag = dragStateRef.current;
    if (!drag) return;
    dragStateRef.current = null;
    if (event.currentTarget.hasPointerCapture(event.pointerId)) {
      event.currentTarget.releasePointerCapture(event.pointerId);
    }
    try {
      setLocalStorageItem(OTHERS_HEIGHT_STORAGE_KEY, othersHeight, Schema.Finite);
    } catch {
      // Ignore storage failures.
    }
  };

  if (props.othersMaximized && props.showOthers) {
    return (
      <div
        ref={attachColumnRef}
        data-ide-right-column=""
        data-ide-others-maximized="true"
        className="relative flex min-h-0 min-w-0 flex-1 flex-col"
      >
        <div
          data-ide-others-island=""
          className="relative flex min-h-0 min-w-0 flex-1 flex-col overflow-hidden bg-background"
        >
          {props.othersSlot}
        </div>
      </div>
    );
  }

  return (
    <div
      ref={attachColumnRef}
      data-ide-right-column=""
      className="relative flex h-full min-h-0 shrink-0 flex-col"
      style={
        {
          [RESIZABLE_WIDTH_PROPERTY]: `${width}px`,
          width: `var(${RESIZABLE_WIDTH_PROPERTY})`,
        } as CSSProperties
      }
    >
      <RightPanelResizeHandle
        handlers={handlers}
        label={gt`Resize chat column`}
        tabIndex={0}
        aria-valuenow={width}
        aria-valuemin={RIGHT_COLUMN_MIN_WIDTH}
        aria-valuemax={maxWidth}
        onKeyDown={(event) => {
          if (event.altKey || event.ctrlKey || event.metaKey) return;
          if (event.key === "ArrowLeft") {
            event.preventDefault();
            setWidth(Math.min(maxWidth, width + 16));
          } else if (event.key === "ArrowRight") {
            event.preventDefault();
            setWidth(Math.max(RIGHT_COLUMN_MIN_WIDTH, width - 16));
          }
        }}
      />

      <div className="flex min-h-0 min-w-0 flex-1 flex-col">{props.chatSlot}</div>

      {props.showOthers ? (
        <div
          data-ide-others-wrapper=""
          className="relative flex min-h-0 min-w-0 shrink-0 flex-col"
          style={{ height: `${othersHeight}px`, maxHeight: "75%" }}
        >
          <div
            role="separator"
            aria-orientation="horizontal"
            aria-label={gt`Resize Others panel`}
            data-ide-others-resize-handle=""
            className="group absolute inset-x-0 -top-[7px] z-30 h-[7px] cursor-row-resize touch-none select-none"
            onPointerDown={handleOthersResizeDown}
            onPointerMove={handleOthersResizeMove}
            onPointerUp={handleOthersResizeEnd}
            onPointerCancel={handleOthersResizeEnd}
            onLostPointerCapture={handleOthersResizeEnd}
          >
            <span
              aria-hidden
              className="pointer-events-none absolute inset-x-3 top-1/2 h-[2px] -translate-y-1/2 rounded-full bg-transparent transition-colors duration-150 group-hover:bg-primary/65 group-active:bg-primary/80"
            />
          </div>
          <div
            data-ide-others-island=""
            className={cn(
              "relative flex min-h-0 min-w-0 flex-1 flex-col overflow-hidden bg-background",
            )}
          >
            {props.othersSlot}
          </div>
        </div>
      ) : null}
    </div>
  );
}
