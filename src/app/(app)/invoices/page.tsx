import type { Metadata } from "next";
import { Receipt } from "lucide-react";
import { ComingSoon } from "@/components/ui/coming-soon";

export const metadata: Metadata = {
  title: "Invoices",
};

export default function Page() {
  return (
    <ComingSoon
      title="Invoices"
      description="Convert approved quotes into invoices and track what is owed."
      icon={Receipt}
    />
  );
}
