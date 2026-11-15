"use client";

import { useState } from "react";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Label } from "@/components/ui/label";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { Switch } from "@/components/ui/switch";
import { Button } from "@/components/ui/button";
import {
  LANGUAGE_OPTIONS,
  TARGET_LANGUAGE_OPTIONS,
  type AppSettings,
} from "@/lib/types";
import { Settings2 } from "lucide-react";

type SettingsDialogProps = {
  settings: AppSettings;
  onChange: (next: AppSettings) => void;
};

export function SettingsDialog({ settings, onChange }: SettingsDialogProps) {
  const [open, setOpen] = useState(false);

  return (
    <>
      <Button
        type="button"
        variant="ghost"
        size="icon"
        className="rounded-full text-white/80 hover:bg-white/10 hover:text-white"
        aria-label="Settings"
        onClick={() => setOpen(true)}
      >
        <Settings2 className="size-5" />
      </Button>

      <Dialog open={open} onOpenChange={setOpen}>
        <DialogContent className="glass-panel gap-0 overflow-hidden rounded-[24px] border-0 p-0 text-white sm:max-w-md">
          <DialogHeader className="px-6 py-5">
            <DialogTitle className="text-xl font-semibold tracking-tight text-white">
              Settings
            </DialogTitle>
            <DialogDescription className="text-[15px] text-white/45">
              Перевод и отображение текста
            </DialogDescription>
          </DialogHeader>

          <div className="space-y-6 px-6 py-6">
            <div className="flex items-center justify-between gap-4">
              <div>
                <Label className="text-[15px] font-medium text-white">
                  Auto-translate
                </Label>
                <p className="mt-0.5 text-sm text-white/40">
                  Перевод под оригинальной строкой
                </p>
              </div>
              <Switch
                checked={settings.autoTranslate}
                onCheckedChange={(autoTranslate) =>
                  onChange({ ...settings, autoTranslate })
                }
              />
            </div>

            <div className="flex items-center justify-between gap-4">
              <div>
                <Label className="text-[15px] font-medium text-white">
                  Show translation
                </Label>
                <p className="mt-0.5 text-sm text-white/40">
                  Показывать вторую строку
                </p>
              </div>
              <Switch
                checked={settings.showTranslation}
                onCheckedChange={(showTranslation) =>
                  onChange({ ...settings, showTranslation })
                }
                disabled={!settings.autoTranslate}
              />
            </div>

            <div className="space-y-2">
              <Label className="text-[15px] font-medium text-white">
                Translate from
              </Label>
              <Select
                value={settings.sourceLang}
                onValueChange={(sourceLang) =>
                  sourceLang && onChange({ ...settings, sourceLang })
                }
              >
                <SelectTrigger className="glass-input h-11 w-full rounded-xl border-0">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  {LANGUAGE_OPTIONS.map((lang) => (
                    <SelectItem key={lang.value} value={lang.value}>
                      {lang.label}
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
            </div>

            <div className="space-y-2">
              <Label className="text-[15px] font-medium text-white">
                Translate to
              </Label>
              <Select
                value={settings.targetLang}
                onValueChange={(targetLang) =>
                  targetLang && onChange({ ...settings, targetLang })
                }
              >
                <SelectTrigger className="glass-input h-11 w-full rounded-xl border-0">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  {TARGET_LANGUAGE_OPTIONS.map((lang) => (
                    <SelectItem key={lang.value} value={lang.value}>
                      {lang.label}
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
            </div>

            {settings.sourceLang === settings.targetLang ? (
              <p className="rounded-2xl bg-white/[0.05] px-3 py-2 text-sm text-white/45">
                From и To одинаковые — перевод выключен.
              </p>
            ) : (
              <p className="text-sm text-white/35">
                Если текст уже на языке To, перевод не показывается.
              </p>
            )}
          </div>
        </DialogContent>
      </Dialog>
    </>
  );
}
