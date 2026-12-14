import type { Metadata } from "next";
import { HardHat } from "lucide-react";
import { ComingSoon } from "@/components/ui/coming-soon";

export const metadata: Metadata = {
  title: "Jobs",
};

export default function Page() {
  return (
    <ComingSoon
      title="Jobs"
      description="Schedule and track jobs from approval through to completion."
      icon={HardHat}
    />
  );
}
