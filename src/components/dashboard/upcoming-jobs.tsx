
import Link from "next/link";
import { CalendarClock, MapPin, UserRound } from "lucide-react";
import { Card, CardHeader } from "@/components/ui/card";
import { JobStatusBadge } from "@/components/ui/status-badge";
import type { JobSummary } from "@/types/dashboard";

export function UpcomingJobs({ jobs }: { jobs: JobSummary[] }) {
  return (
    <Card>
      <CardHeader
        title="Upcoming jobs"
        description="Scheduled work for this week"
        action={
          <Link
            href="/jobs"
            className="text-sm font-medium text-accent-deep hover:underline"
          >
            View all
          </Link>
        }
      />

      {jobs.length > 0 ? (
        <ul className="mt-3 divide-y divide-line">
          {jobs.map((job) => (
            <li key={job.id} className="px-5 py-3.5">
              <div className="flex items-start justify-between gap-3">
                <div className="min-w-0">
                  <p className="truncate text-sm font-medium text-ink">
                    {job.title}
                  </p>

                  <p className="truncate text-xs text-muted">
                    {job.customer}
                  </p>
                </div>

                <JobStatusBadge status={job.status} />
              </div>

              <div className="mt-2 flex flex-wrap gap-x-4 gap-y-1 text-xs text-muted">
                <span className="flex items-center gap-1.5">
                  <CalendarClock className="size-3.5" />
                  {job.when}
                </span>

                <span className="flex items-center gap-1.5">
                  <MapPin className="size-3.5" />
                  {job.area}
                </span>

                <span className="flex items-center gap-1.5">
                  <UserRound className="size-3.5" />
                  {job.assignee}
                </span>
              </div>
            </li>
          ))}
        </ul>
      ) : (
        <div className="px-5 py-10 text-center">
          <p className="text-sm font-medium text-ink">
            No upcoming jobs
          </p>

          <p className="mt-1 text-xs text-muted">
            Your scheduled work, job locations and assigned team members will appear here.
          </p>

          <Link
            href="/jobs"
            className="mt-4 inline-flex text-sm font-semibold text-accent-deep hover:underline"
          >
            View jobs
          </Link>
        </div>
      )}
    </Card>
  );
}
