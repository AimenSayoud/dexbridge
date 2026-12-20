"use client";

import {
  AudioLines,
  FolderSync,
  Lock,
  MonitorSmartphone,
  QrCode,
  Radio,
  Sparkles,
  Wifi,
} from "lucide-react";

const ITEMS = [
  { icon: MonitorSmartphone, label: "scrcpy 5.1 Flex Display" },
  { icon: FolderSync, label: "Zero-ADB Finder WebDAV" },
  { icon: AudioLines, label: "Wi-Fi AudioBridge :47896" },
  { icon: Radio, label: "60 FPS H.265 Streaming" },
  { icon: QrCode, label: "Instant QR + Bonjour Pairing" },
  { icon: Lock, label: "Bearer-Token Local Security" },
  { icon: Wifi, label: "Guided adb tcpip 5555 Recovery" },
  { icon: Sparkles, label: "One UI 8+ Ready" },
];

export function MarqueeStrip() {
  return (
    <div className="relative mx-auto my-4 w-full max-w-6xl overflow-hidden px-4">
      <div className="relative flex overflow-hidden rounded-2xl border border-white/10 bg-[#09101f]/65 py-3 backdrop-blur-md">
        <div className="pointer-events-none absolute inset-y-0 left-0 z-10 w-16 bg-gradient-to-r from-[#050811] to-transparent" />
        <div className="pointer-events-none absolute inset-y-0 right-0 z-10 w-16 bg-gradient-to-l from-[#050811] to-transparent" />

        <div className="flex shrink-0 animate-[marquee_28s_linear_infinite] items-center gap-6 pr-6">
          {[...ITEMS, ...ITEMS].map((item, i) => {
            const Icon = item.icon;
            return (
              <div
                key={`${item.label}-${i}`}
                className="flex shrink-0 items-center gap-2 rounded-full border border-white/10 bg-white/[0.03] px-3.5 py-1.5 text-xs font-medium text-slate-300"
              >
                <Icon className="h-3.5 w-3.5 text-cyan-300" />
                <span>{item.label}</span>
              </div>
            );
          })}
        </div>
      </div>
    </div>
  );
}
