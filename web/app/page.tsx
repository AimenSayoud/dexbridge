"use client";

import { useState } from "react";
import { BentoShowcase } from "@/components/BentoShowcase";
import { HeroBridge } from "@/components/HeroBridge";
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
        <BentoShowcase mode={mode} />
        <PortsArchitecture mode={mode} />
        <QuickStart />
      </main>
      <footer className="border-t border-white/10 bg-[#04070f]/80 py-8 text-center text-xs text-slate-500">
        <div className="mx-auto flex max-w-6xl flex-col items-center justify-between gap-2 px-4 sm:flex-row">
          <span>DexBridge — macOS SwiftUI × Kotlin Multiplatform Android</span>
          <span>Built with Next.js 16 · Tailwind CSS v4 · Framer Motion</span>
        </div>
      </footer>
    </div>
  );
}
