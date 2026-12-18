import { useSyncExternalStore } from "react";

const ISLANDS_UI_STORAGE_KEY = "t3code:islands-ui:v1";
const listeners = new Set<() => void>();

function readStoredIslandsUi(): boolean {
  if (typeof window === "undefined") return true;
  try {
    const raw = window.localStorage.getItem(ISLANDS_UI_STORAGE_KEY);
    if (raw === null) return true;
    return raw !== "false" && raw !== "0";
  } catch {
    return true;
  }
}

let islandsUiEnabled = readStoredIslandsUi();

function applyIslandsAttribute(enabled: boolean): void {
  if (typeof document === "undefined") return;
  document.documentElement.dataset.islandsUi = enabled ? "true" : "false";
}

applyIslandsAttribute(islandsUiEnabled);

function subscribe(listener: () => void): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

function getSnapshot(): boolean {
  return islandsUiEnabled;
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
  for (const listener of listeners) listener();
}

export function useIslandsUi(): readonly [boolean, (enabled: boolean) => void] {
  const enabled = useSyncExternalStore(subscribe, getSnapshot, () => true);
  return [enabled, setIslandsUiEnabled] as const;
}
