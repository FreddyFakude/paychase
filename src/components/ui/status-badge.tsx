import type { InvoiceStatus, JobStatus, QuoteStatus } from "@/types/dashboard";

type Tone = "green" | "blue" | "amber" | "red" | "gray";

const toneClasses: Record<Tone, { badge: string; dot: string }> = {
  green: { badge: "bg-brand-soft text-brand-deep", dot: "bg-brand" },
  blue: { badge: "bg-accent-soft text-accent-deep", dot: "bg-accent" },
  amber: { badge: "bg-warn-soft text-warn-deep", dot: "bg-warn" },
  red: { badge: "bg-danger-soft text-danger-deep", dot: "bg-danger" },
  gray: { badge: "bg-surface text-muted ring-1 ring-inset ring-line", dot: "bg-muted" },
};

export function StatusBadge({ tone, label }: { tone: Tone; label: string }) {
  const classes = toneClasses[tone];
  return (
    <span
      className={`inline-flex items-center gap-1.5 whitespace-nowrap rounded-full px-2 py-0.5 text-xs font-medium ${classes.badge}`}
    >
      <span className={`size-1.5 rounded-full ${classes.dot}`} aria-hidden="true" />
      {label}
    </span>
  );
}

const quoteStatuses: Record<QuoteStatus, { label: string; tone: Tone }> = {
  draft: { label: "Draft", tone: "gray" },
  sent: { label: "Sent", tone: "blue" },
  approved: { label: "Approved", tone: "green" },
  declined: { label: "Declined", tone: "red" },
};

const invoiceStatuses: Record<InvoiceStatus, { label: string; tone: Tone }> = {
  sent: { label: "Sent", tone: "blue" },
  partially_paid: { label: "Part paid", tone: "amber" },
  paid: { label: "Paid", tone: "green" },
  overdue: { label: "Overdue", tone: "red" },
};

const jobStatuses: Record<JobStatus, { label: string; tone: Tone }> = {
  scheduled: { label: "Scheduled", tone: "blue" },
  in_progress: { label: "In progress", tone: "green" },
  on_hold: { label: "On hold", tone: "amber" },
};

export function QuoteStatusBadge({ status }: { status: QuoteStatus }) {
  return <StatusBadge {...quoteStatuses[status]} />;
}

export function InvoiceStatusBadge({ status }: { status: InvoiceStatus }) {
  return <StatusBadge {...invoiceStatuses[status]} />;
}

export function JobStatusBadge({ status }: { status: JobStatus }) {
  return <StatusBadge {...jobStatuses[status]} />;
}
