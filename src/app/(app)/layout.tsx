
import type { ReactNode } from "react";
import { redirect } from "next/navigation";
import { connection } from "next/server";

import { createClient } from "@/lib/supabase/server";
import { AppShell } from "@/components/layout/app-shell";

// Authenticated pages require request-specific Supabase data.
export const instant = false;

export default async function AppLayout({
  children,
}: {
  children: ReactNode;
}) {
  await connection();

  const supabase = await createClient();

  const {
    data: { user },
    error: authError,
  } = await supabase.auth.getUser();

  if (authError || !user) {
    redirect("/login");
  }

  // Find the business membership for the logged-in user.
  const { data: membership, error: membershipError } =
    await supabase
      .from("business_memberships")
      .select("business_id")
      .eq("user_id", user.id)
      .limit(1)
      .maybeSingle();

  if (membershipError) {
    console.error(
      "[PayChase] Business membership check failed:",
      membershipError
    );

    throw new Error(
      "Unable to verify your PayChase business membership."
    );
  }

  if (!membership) {
    redirect("/onboarding/business");
  }

  // Retrieve the actual business name.
  const { data: business, error: businessError } =
    await supabase
      .from("businesses")
      .select("name")
      .eq("id", membership.business_id)
      .maybeSingle();

  if (businessError) {
    console.error(
      "[PayChase] Business details retrieval failed:",
      businessError
    );

    throw new Error(
      "Unable to retrieve your PayChase business details."
    );
  }

  if (!business?.name) {
    throw new Error(
      "Your PayChase business name could not be found."
    );
  }

  return (
    <AppShell businessName={business.name}>
      {children}
    </AppShell>
  );
}
