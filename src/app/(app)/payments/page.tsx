import type { Metadata } from "next";
import { Wallet } from "lucide-react";
import { ComingSoon } from "@/components/ui/coming-soon";

export const metadata: Metadata = {
  title: "Payments",
};

export default function Page() {
  return (
    <ComingSoon
      title="Payments"
      description="Record deposits and part-payments and see every settlement."
      icon={Wallet}
    />
  );
}
