import type {
  EditorId,
  EnvironmentId,
  ProjectId,
  ResolvedKeybindingsConfig,
  ScopedThreadRef,
} from "@t3tools/contracts";
import { T, useGT } from "gt-react";
import { FileCode2Icon, FolderIcon, GitCompareArrowsIcon, XIcon } from "lucide-react";
import { lazy, Suspense } from "react";

import type { DraftId } from "~/composerDraftStore";
import { isElectron } from "~/env";
import { cn } from "~/lib/utils";
import { type FileTabMode, type RightPanelSurface, useRightPanelStore } from "~/rightPanelStore";
import { Button } from "~/components/ui/button";
import { ScrollArea } from "~/components/ui/scroll-area";
import { SharedTooltipTrigger } from "~/components/ui/shared-tooltip";
import { COLLAPSED_SIDEBAR_TITLEBAR_INSET_CLASS } from "~/workspaceTitlebar";

const FilePreviewPanel = lazy(() => import("../components/files/FilePreviewPanel"));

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
  readonly diffAvailable: boolean;
  readonly onActivateFile: (surface: FileSurface) => void;
  readonly onKeepFile: (relativePath: string) => void;
  readonly onCloseFile: (surface: FileSurface) => void;
  readonly onOpenFile: (relativePath: string, tabMode?: FileTabMode) => void;
  readonly onAttachFile?: ((readFile: () => Promise<File>) => Promise<void>) | undefined;
  readonly onPendingChange: (relativePath: string, pending: boolean) => void;
  readonly onOpenDiff?: (() => void) | undefined;
}

export function IdeCodeCenterPanel(props: IdeCodeCenterPanelProps) {
  const gt = useGT();
  const { activeFileSurface, fileSurfaces, pendingSurfaceIds } = props;
  const attachment = activeFileSurface?.attachment;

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
              <div
                data-active-tab="true"
                className="flex h-6 items-center gap-1.5 rounded-md bg-accent px-2 text-xs font-medium text-foreground [-webkit-app-region:no-drag]"
              >
                <FolderIcon className="size-3.5 text-muted-foreground" />
                <span className="truncate">{props.projectName}</span>
              </div>
            ) : (
              fileSurfaces.map((surface) => {
                const active = activeFileSurface?.id === surface.id;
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
                        onClick={() => props.onActivateFile(surface)}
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

        {props.diffAvailable && props.onOpenDiff ? (
          <SharedTooltipTrigger
            render={
              <Button
                type="button"
                size="xs"
                variant="ghost-muted"
                className="shrink-0 [-webkit-app-region:no-drag]"
                onClick={props.onOpenDiff}
              >
                <GitCompareArrowsIcon className="size-3.5" />
                <span className="hidden lg:inline">
                  <T>Diff</T>
                </span>
              </Button>
            }
            label={gt`Open Diff in Others panel`}
            side="bottom"
          />
        ) : null}
      </header>

      <div className="flex min-h-0 min-w-0 flex-1 flex-col overflow-hidden">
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
      </div>
    </section>
  );
}
