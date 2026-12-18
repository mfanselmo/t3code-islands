import type {
  EditorId,
  EnvironmentId,
  ProjectId,
  ResolvedKeybindingsConfig,
  ScopedThreadRef,
} from "@t3tools/contracts";
import { scopedThreadKey } from "@t3tools/client-runtime/environment";
import { T, useGT } from "gt-react";
import { FileCode2Icon, FolderIcon, GitCompareArrowsIcon, XIcon } from "lucide-react";
import { lazy, Suspense, useState } from "react";

import type { DraftId } from "~/composerDraftStore";
import { isElectron } from "~/env";
import { cn } from "~/lib/utils";
import { type FileTabMode, type RightPanelSurface, useRightPanelStore } from "~/rightPanelStore";
import { ScrollArea } from "~/components/ui/scroll-area";
import { SharedTooltipTrigger } from "~/components/ui/shared-tooltip";
import { COLLAPSED_SIDEBAR_TITLEBAR_INSET_CLASS } from "~/workspaceTitlebar";

const FilePreviewPanel = lazy(() => import("../components/files/FilePreviewPanel"));
const DiffPanel = lazy(() => import("../components/DiffPanel"));

type FileSurface = Extract<RightPanelSurface, { kind: "file" }>;

function fileTabTitle(surface: FileSurface): string {
  if (surface.attachment) return surface.attachment.name;
  const trimmed = surface.relativePath.replace(/\/+$/u, "");
  const slashIndex = trimmed.lastIndexOf("/");
  return slashIndex === -1 ? trimmed : trimmed.slice(slashIndex + 1);
}

export interface IdeCodeCenterPanelProps {
  readonly environmentId: EnvironmentId;
  readonly threadRef: ScopedThreadRef;
  readonly serverThreadRef: ScopedThreadRef | null;
  readonly composerDraftTarget: ScopedThreadRef | DraftId;
  readonly projectId?: ProjectId | undefined;
  readonly projectName: string;
  readonly workspaceRoot: string;
  readonly keybindings: ResolvedKeybindingsConfig;
  readonly availableEditors: ReadonlyArray<EditorId>;
  readonly fileSurfaces: ReadonlyArray<FileSurface>;
  readonly activeFileSurface: FileSurface | null;
  readonly pendingSurfaceIds: ReadonlySet<string>;
  readonly workspaceMutationId: string | null;
  readonly workspaceRevision: string | null;
  readonly diffAvailable: boolean;
  readonly onActivateFile: (surface: FileSurface) => void;
  readonly onKeepFile: (relativePath: string) => void;
  readonly onCloseFile: (surface: FileSurface) => void;
  readonly onOpenFile: (relativePath: string, tabMode?: FileTabMode) => void;
  readonly onAttachFile?: ((readFile: () => Promise<File>) => Promise<void>) | undefined;
  readonly onPendingChange: (relativePath: string, pending: boolean) => void;
}

export function IdeCodeCenterPanel(props: IdeCodeCenterPanelProps) {
  const gt = useGT();
  const { activeFileSurface, fileSurfaces, pendingSurfaceIds } = props;
  const attachment = activeFileSurface?.attachment;
  const [viewMode, setViewMode] = useState<"files" | "diff">("files");
  const fileSelectionKey = activeFileSurface
    ? `${activeFileSurface.id}:${activeFileSurface.revealRequestId}`
    : null;
  const [lastFileSelectionKey, setLastFileSelectionKey] = useState<string | null>(fileSelectionKey);
  if (fileSelectionKey !== lastFileSelectionKey) {
    setLastFileSelectionKey(fileSelectionKey);
    if (fileSelectionKey !== null && viewMode === "diff") {
      setViewMode("files");
    }
  }
  const showingDiff = viewMode === "diff" && props.diffAvailable;

  return (
    <section
      aria-label={gt`Code and files`}
      data-ide-code-island=""
      className="flex min-h-0 min-w-0 flex-1 flex-col overflow-hidden bg-background"
    >
      <header
        data-ide-code-tabbar=""
        className={cn(
          "flex h-[var(--workspace-topbar-height)] min-h-[var(--workspace-topbar-height)] shrink-0 items-center gap-1 border-b border-border/70 px-2",
          isElectron && "drag-region",
          COLLAPSED_SIDEBAR_TITLEBAR_INSET_CLASS,
        )}
      >
        <ScrollArea radius="none" hideScrollbars scrollFade className="min-w-0 flex-1">
          <div className="flex h-full w-max min-w-full items-center gap-1 py-1">
            {fileSurfaces.length === 0 ? (
              <button
                type="button"
                data-active-tab={!showingDiff ? "true" : "false"}
                className={cn(
                  "flex h-6 cursor-pointer items-center gap-1.5 rounded-md px-2 text-xs font-medium transition-colors [-webkit-app-region:no-drag]",
                  !showingDiff
                    ? "bg-accent text-foreground"
                    : "text-muted-foreground hover:bg-accent/60 hover:text-foreground",
                )}
                onClick={() => setViewMode("files")}
              >
                <FolderIcon className="size-3.5 text-muted-foreground" />
                <span className="truncate">{props.projectName}</span>
              </button>
            ) : (
              fileSurfaces.map((surface) => {
                const active = !showingDiff && activeFileSurface?.id === surface.id;
                const pending = pendingSurfaceIds.has(surface.id);
                const title = fileTabTitle(surface);
                return (
                  <SharedTooltipTrigger
                    key={surface.id}
                    label={surface.relativePath}
                    side="bottom"
                    render={
                      <div
                        data-active-tab={active ? "true" : "false"}
                        className={cn(
                          "group/tab relative flex h-6 max-w-44 shrink-0 cursor-pointer items-center gap-1 rounded-md pr-1 pl-2 text-xs transition-colors [-webkit-app-region:no-drag]",
                          active
                            ? "bg-accent text-foreground"
                            : "text-muted-foreground hover:bg-accent/60 hover:text-foreground",
                        )}
                        onClick={() => {
                          setViewMode("files");
                          props.onActivateFile(surface);
                        }}
                        onDoubleClick={() => {
                          if (!surface.attachment) props.onKeepFile(surface.relativePath);
                        }}
                        onAuxClick={(event) => {
                          if (event.button === 1) {
                            event.preventDefault();
                            props.onCloseFile(surface);
                          }
                        }}
                      />
                    }
                  >
                    <FileCode2Icon className="size-3.5 shrink-0 opacity-75" />
                    <span className={cn("truncate", surface.tabMode === "preview" && "italic")}>
                      {title}
                    </span>
                    {pending ? (
                      <span aria-hidden className="size-1.5 shrink-0 rounded-full bg-primary" />
                    ) : null}
                    <button
                      type="button"
                      aria-label={gt`Close ${{ title }}`}
                      className="flex size-4 shrink-0 items-center justify-center rounded-sm text-muted-foreground opacity-70 hover:bg-muted hover:text-foreground hover:opacity-100"
                      onClick={(event) => {
                        event.stopPropagation();
                        props.onCloseFile(surface);
                      }}
                    >
                      <XIcon className="size-3" />
                    </button>
                  </SharedTooltipTrigger>
                );
              })
            )}
          </div>
        </ScrollArea>

        {props.diffAvailable ? (
          <SharedTooltipTrigger
            render={
              <button
                type="button"
                aria-pressed={showingDiff}
                data-active-tab={showingDiff ? "true" : "false"}
                className={cn(
                  "flex h-6 shrink-0 cursor-pointer items-center gap-1.5 rounded-md px-2 text-xs font-medium transition-colors [-webkit-app-region:no-drag]",
                  showingDiff
                    ? "bg-accent text-foreground"
                    : "text-muted-foreground hover:bg-accent/60 hover:text-foreground",
                )}
                onClick={() => setViewMode((current) => (current === "diff" ? "files" : "diff"))}
              >
                <GitCompareArrowsIcon className="size-3.5" />
                <span className="hidden lg:inline">
                  <T>Diff</T>
                </span>
              </button>
            }
            label={showingDiff ? gt`Return to files` : gt`Show changed files diff in this panel`}
            side="bottom"
          />
        ) : null}
      </header>

      <div className="flex min-h-0 min-w-0 flex-1 flex-col overflow-hidden">
        {showingDiff ? (
          <Suspense fallback={null}>
            <DiffPanel
              key={scopedThreadKey(props.threadRef)}
              mode="embedded"
              threadRef={props.serverThreadRef}
              composerDraftTarget={props.composerDraftTarget}
              workspaceMutationId={props.workspaceRevision}
              visible={true}
              fileTreeSide="left"
              defaultFileTreeOpen={true}
              singleFileView={true}
              initialSelectedFilePath={activeFileSurface?.relativePath ?? null}
            />
          </Suspense>
        ) : (
          <Suspense fallback={null}>
            <FilePreviewPanel
              key={`${props.environmentId}:${
                attachment ? `attachment:${attachment.id}` : props.workspaceRoot
              }`}
              environmentId={props.environmentId}
              cwd={props.workspaceRoot}
              projectName={props.projectName}
              projectId={props.projectId}
              threadRef={props.threadRef}
              composerDraftTarget={props.composerDraftTarget}
              keybindings={props.keybindings}
              availableEditors={props.availableEditors}
              openInShortcutEnabled={true}
              explorerSide="left"
              relativePath={activeFileSurface?.relativePath ?? null}
              {...(attachment ? { attachment } : {})}
              revealLine={activeFileSurface?.revealLine ?? null}
              revealRequestId={activeFileSurface?.revealRequestId ?? 0}
              onOpenFile={props.onOpenFile}
              onAttachFile={props.onAttachFile}
              onNavigateFolder={(relativePath, folderTrail, keepSource) => {
                const targetId = activeFileSurface?.id ?? "files";
                useRightPanelStore
                  .getState()
                  .navigateFolder(props.threadRef, targetId, relativePath, folderTrail, keepSource);
              }}
              folderTrail={activeFileSurface?.folderTrail}
              onPendingChange={props.onPendingChange}
              selectedFilePending={
                activeFileSurface !== null && pendingSurfaceIds.has(activeFileSurface.id)
              }
              workspaceMutationId={props.workspaceMutationId}
            />
          </Suspense>
        )}
      </div>
    </section>
  );
}
