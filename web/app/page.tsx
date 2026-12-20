"use client";

import { useState } from "react";
import { BentoShowcase } from "@/components/BentoShowcase";
import { DexSidebarShowcase } from "@/components/DexSidebarShowcase";
import { FaqSection } from "@/components/FaqSection";
import { HeroBridge } from "@/components/HeroBridge";
import { MarqueeStrip } from "@/components/MarqueeStrip";
import { Navbar } from "@/components/Navbar";
import { PortsArchitecture } from "@/components/PortsArchitecture";
import { QuickStart } from "@/components/QuickStart";
import { SpotlightGrid } from "@/components/SpotlightGrid";
import { BridgeMode } from "@/lib/dexbridge-data";

export default function Home() {
  const [mode, setMode] = useState<BridgeMode>("full");

  return (
    <div className="relative flex min-h-screen flex-col">
      <SpotlightGrid />
      <Navbar />
      <main className="flex-1">
        <HeroBridge mode={mode} onModeChange={setMode} />
        <MarqueeStrip />
        <BentoShowcase mode={mode} />
        <DexSidebarShowcase />
        <PortsArchitecture mode={mode} />
        <FaqSection />
        <QuickStart />
      </main>
      <footer className="border-t border-white/10 bg-[#04070f]/80 py-8 text-center text-xs text-slate-500">
        <div className="mx-auto flex max-w-6xl flex-col items-center justify-between gap-2 px-4 sm:flex-row">
          <span>DexBridge — macOS SwiftUI × Kotlin Multiplatform Android</span>
          <span>One UI DeX · Finder WebDAV · Wi-Fi AudioBridge</span>
        </div>
      </footer>
    </div>
  );
}
