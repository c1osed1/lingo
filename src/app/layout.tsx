import type { Metadata } from "next";
import { Manrope } from "next/font/google";
import "./globals.css";

const manrope = Manrope({
  variable: "--font-sans",
  subsets: ["latin", "cyrillic"],
  weight: ["400", "500", "600", "700", "800"],
});

export const metadata: Metadata = {
  title: "Lyrics Player",
  description:
    "Local music player with synced lyrics from lrclib.net and soft auto-translations.",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="ru" className={`${manrope.variable} dark h-full antialiased`}>
      <body className="min-h-full bg-[#1a1a1a] font-sans text-white antialiased">
        {children}
      </body>
    </html>
  );
}
