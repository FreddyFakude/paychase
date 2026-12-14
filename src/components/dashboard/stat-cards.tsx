
import {
  AlertTriangle,
  Clock,
  TrendingUp,
  Wallet,
  type LucideIcon,
} from "lucide-react";

import { formatZAR } from "@/lib/format";
import type { DashboardStatCardData } from "@/types/dashboard";

const toneStyles: Record<
  DashboardStatCardData["tone"],
  { icon: string; Icon: LucideIcon }
> = {
  navy: {
    icon: "bg-navy/10 text-navy",
    Icon: TrendingUp,
  },
  amber: {
    icon: "bg-warn-soft text-warn-deep",
    Icon: Clock,
  },
  green: {
    icon: "bg-brand-soft text-brand-deep",
    Icon: Wallet,
  },
  red: {
    icon: "bg-danger-soft text-danger-deep",
    Icon: AlertTriangle,
  },
};

export function StatCards({
  stats,
}: {
  stats: DashboardStatCardData[];
}) {
  return (
    <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4">
      {stats.map((stat) => {
        const { icon, Icon } = toneStyles[stat.tone];

        const displayValue =
          stat.valueType === "currency"
            ? formatZAR(stat.value)
            : new Intl.NumberFormat("en-ZA").format(stat.value);

        return (
          <div
            key={stat.id}
            className="rounded-xl border border-line bg-white p-5 shadow-card"
          >
            <div className="flex items-center justify-between">
              <p className="text-sm font-medium text-muted">
                {stat.label}
              </p>

              <span
                className={`flex size-9 items-center justify-center rounded-lg ${icon}`}
              >
                <Icon className="size-[18px]" />
              </span>
            </div>

            <p className="mt-3 text-[1.75rem] font-semibold leading-none tracking-tight text-navy tabular-nums">
              {displayValue}
            </p>

            {stat.hint && (
              <p className="mt-3 text-xs text-muted">
                {stat.hint}
              </p>
            )}
          </div>
        );
      })}
    </div>
  );
}
