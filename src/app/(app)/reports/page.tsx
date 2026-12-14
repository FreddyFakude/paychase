import type { Metadata } from "next";
import { BarChart3 } from "lucide-react";
import { ComingSoon } from "@/components/ui/coming-soon";

export const metadata: Metadata = {
  title: "Reports",
};

export default function Page() {
  return (
    <ComingSoon
      title="Reports"
      description="See revenue, outstanding balances and business performance."
      icon={BarChart3}
    />
  );
}
