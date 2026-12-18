import { useSyncExternalStore } from "react";

const ISLANDS_UI_STORAGE_KEY = "t3code:islands-ui:v1";
const IDE_LAYOUT_STORAGE_KEY = "t3code:ide-layout:v1";

const islandsListeners = new Set<() => void>();
const ideLayoutListeners = new Set<() => void>();

function readStoredBoolean(key: string, defaultValue: boolean): boolean {
  if (typeof window === "undefined") return defaultValue;
  try {
    const raw = window.localStorage.getItem(key);
    if (raw === null) return defaultValue;
    return raw !== "false" && raw !== "0";
  } catch {
    return defaultValue;
  }
}

let islandsUiEnabled = readStoredBoolean(ISLANDS_UI_STORAGE_KEY, true);
let ideLayoutEnabled = readStoredBoolean(IDE_LAYOUT_STORAGE_KEY, true);

function applyIslandsAttribute(enabled: boolean): void {
  if (typeof document === "undefined") return;
  document.documentElement.dataset.islandsUi = enabled ? "true" : "false";
}

function applyIdeLayoutAttribute(enabled: boolean): void {
  if (typeof document === "undefined") return;
  document.documentElement.dataset.ideLayout = enabled ? "true" : "false";
}

applyIslandsAttribute(islandsUiEnabled);
applyIdeLayoutAttribute(ideLayoutEnabled);

function subscribeIslands(listener: () => void): () => void {
  islandsListeners.add(listener);
  return () => {
    islandsListeners.delete(listener);
  };
}

function subscribeIdeLayout(listener: () => void): () => void {
  ideLayoutListeners.add(listener);
  return () => {
    ideLayoutListeners.delete(listener);
  };
}

export function setIslandsUiEnabled(enabled: boolean): void {
  if (islandsUiEnabled === enabled) return;
  islandsUiEnabled = enabled;
  applyIslandsAttribute(enabled);
  try {
    window.localStorage.setItem(ISLANDS_UI_STORAGE_KEY, enabled ? "true" : "false");
  } catch {
    // Ignore storage errors in restricted contexts.
  }
  for (const listener of islandsListeners) listener();
}

export function useIslandsUi(): readonly [boolean, (enabled: boolean) => void] {
  const enabled = useSyncExternalStore(
    subscribeIslands,
    () => islandsUiEnabled,
    () => true,
  );
  return [enabled, setIslandsUiEnabled] as const;
}

export function setIdeLayoutEnabled(enabled: boolean): void {
  if (ideLayoutEnabled === enabled) return;
  ideLayoutEnabled = enabled;
  applyIdeLayoutAttribute(enabled);
  try {
    window.localStorage.setItem(IDE_LAYOUT_STORAGE_KEY, enabled ? "true" : "false");
  } catch {
    // Ignore storage errors in restricted contexts.
  }
  for (const listener of ideLayoutListeners) listener();
}

export function useIdeLayout(): readonly [boolean, (enabled: boolean) => void] {
  const enabled = useSyncExternalStore(
    subscribeIdeLayout,
    () => ideLayoutEnabled,
    () => true,
  );
  return [enabled, setIdeLayoutEnabled] as const;
}
