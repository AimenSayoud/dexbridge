"use client";

import { useState } from "react";
import { AnimatePresence, motion } from "framer-motion";
import { ChevronDown, HelpCircle } from "lucide-react";

const FAQS = [
  {
    q: "Can I share files and route audio without a USB cable or ADB?",
    a: "Yes. Once paired via Bonjour or QR code, Finder WebDAV (:47895), file push, clipboard sync, and AudioBridge (:47896) run purely over Wi-Fi without ADB or scrcpy.",
  },
  {
    q: "What happens if my phone restarts and gets a new Wi-Fi IP?",
    a: "GalaxDeck detects the unreachable ADB endpoint, notifies you, and offers a one-click USB recovery prompt that runs adb tcpip 5555 and saves the refreshed wireless address automatically.",
  },
  {
    q: "Why does GalaxDeck use scrcpy 5.1 with --flex-display and H.265?",
    a: "On One UI 8, --flex-display resizes the virtual DeX display dynamically when you resize the macOS window without restarting the stream, while 1920x1080/160 at 60 FPS H.265 prevents encoder throttling.",
  },
  {
    q: "How are the local HTTP and WebDAV ports secured?",
    a: "The local Agent Bridge (:47894) and WebDAV file server (:47895) require per-session bearer/Basic authentication, sanitize URL handoffs, and restrict storage access safely to /sdcard.",
  },
];

export function FaqSection() {
  const [openIdx, setOpenIdx] = useState<number | null>(0);

  return (
    <section className="mx-auto w-full max-w-4xl px-4 py-10">
      <div className="mb-8 text-center">
        <span className="inline-flex items-center gap-1.5 text-xs font-semibold tracking-wider text-cyan-300 uppercase">
          <HelpCircle className="h-3.5 w-3.5" />
          Common Questions
        </span>
        <h2 className="mt-2 text-2xl font-bold text-white sm:text-3xl">
          How the bridge works under the hood
        </h2>
      </div>

      <div className="space-y-3">
        {FAQS.map((item, idx) => {
          const isOpen = openIdx === idx;
          return (
            <div
              key={item.q}
              className="overflow-hidden rounded-2xl border border-white/10 bg-[#09101f]/80 backdrop-blur-md"
            >
              <button
                type="button"
                onClick={() => setOpenIdx(isOpen ? null : idx)}
                className="flex w-full items-center justify-between gap-4 px-5 py-4 text-left text-sm font-semibold text-white transition hover:bg-white/[0.02]"
              >
                <span>{item.q}</span>
                <ChevronDown
                  className={`h-4 w-4 shrink-0 text-cyan-300 transition-transform duration-200 ${
                    isOpen ? "rotate-180" : ""
                  }`}
                />
              </button>
              <AnimatePresence initial={false}>
                {isOpen && (
                  <motion.div
                    initial={{ height: 0, opacity: 0 }}
                    animate={{ height: "auto", opacity: 1 }}
                    exit={{ height: 0, opacity: 0 }}
                    transition={{ duration: 0.22 }}
                    className="overflow-hidden"
                  >
                    <p className="border-t border-white/5 px-5 py-4 text-xs leading-relaxed text-slate-300 sm:text-sm">
                      {item.a}
                    </p>
                  </motion.div>
                )}
              </AnimatePresence>
            </div>
          );
        })}
      </div>
    </section>
  );
}
