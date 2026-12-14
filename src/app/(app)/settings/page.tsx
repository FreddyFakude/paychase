import type { Metadata } from "next";
import { Settings } from "lucide-react";
import { ComingSoon } from "@/components/ui/coming-soon";

export const metadata: Metadata = {
  title: "Settings",
};

export default function Page() {
  return (
    <ComingSoon
      title="Settings"
      description="Manage your business profile, VAT details and preferences."
      icon={Settings}
    />
  );
}
