"use client";

import { useCallback, useSyncExternalStore } from "react";
import {
  getServerSettings,
  loadSettings,
  saveSettings,
  subscribeSettings,
} from "@/lib/settings";
import type { AppSettings } from "@/lib/types";

export function useSettings() {
  const settings = useSyncExternalStore(
    subscribeSettings,
    loadSettings,
    getServerSettings,
  );

  const setSettings = useCallback((next: AppSettings) => {
    saveSettings(next);
  }, []);

  return [settings, setSettings] as const;
}
