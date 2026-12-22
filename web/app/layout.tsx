import type { Metadata } from "next";
import { Geist, Geist_Mono } from "next/font/google";
import "./globals.css";

const geistSans = Geist({
  variable: "--font-geist-sans",
  subsets: ["latin"],
});

const geistMono = Geist_Mono({
  variable: "--font-geist-mono",
  subsets: ["latin"],
});

const SITE_URL = "https://galaxdeck.vercel.app";

export const metadata: Metadata = {
  metadataBase: new URL(SITE_URL),
  title: {
    default: "GalaxDeck — Samsung DeX on macOS & Wireless Android Continuity",
    template: "%s | GalaxDeck",
  },
  description:
    "Native Samsung DeX for macOS and wireless Android Continuity. Stream One UI 8+ DeX at 60 FPS via scrcpy 5.1, share files to Finder without USB/ADB, and route Mac audio to Android over Wi-Fi.",
  keywords: [
    "GalaxDeck",
    "Samsung DeX macOS",
    "Samsung DeX for Mac",
    "One UI 8 DeX Mac",
    "scrcpy flex-display macOS",
    "Android Continuity macOS",
    "Mac to Android file transfer without ADB",
    "Finder WebDAV Android",
    "Mac audio to Android Wi-Fi",
    "ScreenCaptureKit Android audio",
  ],
  alternates: {
    canonical: "/",
  },
  openGraph: {
    type: "website",
    url: SITE_URL,
    title: "GalaxDeck — Samsung DeX on macOS & Wireless Android Continuity",
    description:
      "Stream One UI 8+ DeX at 60 FPS, mount phone storage in Finder without ADB, and route audio over Wi-Fi.",
    siteName: "GalaxDeck",
    images: [
      {
        url: "/assets/cover.png",
        width: 1200,
        height: 675,
        alt: "GalaxDeck — Samsung DeX and Android Continuity for macOS",
      },
    ],
  },
  twitter: {
    card: "summary_large_image",
    title: "GalaxDeck — Samsung DeX on macOS & Wireless Android Continuity",
    description:
      "Stream One UI 8+ DeX at 60 FPS, share files without ADB, and route Mac audio to Android over Wi-Fi.",
    images: ["/assets/cover.png"],
  },
  robots: {
    index: true,
    follow: true,
    googleBot: {
      index: true,
      follow: true,
      "max-image-preview": "large",
      "max-snippet": -1,
    },
  },
  icons: {
    icon: "/assets/icon.png",
  },
};

const jsonLd = {
  "@context": "https://schema.org",
  "@type": "SoftwareApplication",
  name: "GalaxDeck",
  applicationCategory: "UtilitiesApplication",
  operatingSystem: "macOS 14+, Android 10+",
  softwareVersion: "1.0.2",
  url: SITE_URL,
  downloadUrl:
    "https://github.com/AimenSayoud/galaxdeck/releases/latest",
  description:
    "Native SwiftUI macOS and Kotlin Multiplatform Android continuity suite for Samsung DeX (One UI 8+), cable-free Finder WebDAV file sharing, and Wi-Fi system audio routing.",
  offers: {
    "@type": "Offer",
    price: "0",
    priceCurrency: "USD",
  },
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html
      lang="en"
      className={`${geistSans.variable} ${geistMono.variable} dark h-full antialiased`}
    >
      <body className="min-h-full flex flex-col bg-[#050811] text-slate-100 selection:bg-cyan-500/30 selection:text-cyan-200">
        <script
          type="application/ld+json"
          dangerouslySetInnerHTML={{ __html: JSON.stringify(jsonLd) }}
        />
        {children}
      </body>
    </html>
  );
}
