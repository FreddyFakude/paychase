import type { LucideIcon } from "lucide-react";
import { PageHeader } from "@/components/ui/page-header";

type ComingSoonProps = {
  title: string;
  description: string;
  icon: LucideIcon;
};

// Placeholder shown on sections we have not built yet, so navigation never leads to a 404.
export function ComingSoon({ title, description, icon: Icon }: ComingSoonProps) {
  return (
    <div className="space-y-6">
      <PageHeader title={title} />
      <div className="flex flex-col items-center rounded-xl border border-dashed border-line bg-white px-6 py-16 text-center">
        <span className="flex size-12 items-center justify-center rounded-xl bg-brand-soft text-brand-deep">
          <Icon className="size-6" />
        </span>
        <h2 className="mt-4 text-base font-semibold text-navy">{title} is coming soon</h2>
        <p className="mt-1 max-w-sm text-sm text-muted">{description}</p>
      </div>
    </div>
  );
}
