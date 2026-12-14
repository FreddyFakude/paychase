import type { Metadata } from "next";
import { Users } from "lucide-react";
import { ComingSoon } from "@/components/ui/coming-soon";

export const metadata: Metadata = {
  title: "Customers",
};

export default function Page() {
  return (
    <ComingSoon
      title="Customers"
      description="Keep every customer's details, quotes and invoices in one place."
      icon={Users}
    />
  );
}
