import type { Metadata } from "next";

// Account recovery page: reachable while logged out, kept out of search results
export const metadata: Metadata = {
  title: "Forgot password",
  robots: { index: false, follow: false },
};

export default function Layout({ children }: { children: React.ReactNode }) {
  return children;
}
