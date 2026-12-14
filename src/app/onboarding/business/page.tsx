
"use client";

import { useEffect, useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";
import { Loader2, Building2 } from "lucide-react";

import { createClient } from "@/lib/supabase/client";

type BusinessForm = {
  name: string;
  legal_name: string;
  registration_number: string;
  email: string;
  phone: string;
};

const initialForm: BusinessForm = {
  name: "",
  legal_name: "",
  registration_number: "",
  email: "",
  phone: "",
};

const inputClass =
  "w-full rounded-lg border border-slate-200 bg-white px-3.5 py-2.5 text-sm text-ink outline-none transition placeholder:text-slate-400 focus:border-accent focus:ring-2 focus:ring-accent/15 disabled:bg-slate-50";

const labelClass =
  "mb-1.5 block text-sm font-medium text-slate-700";

export default function BusinessOnboardingPage() {
  const router = useRouter();

  const [form, setForm] = useState<BusinessForm>(initialForm);
  const [checking, setChecking] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    let active = true;

    async function checkAccount() {
      try {
        const supabase = createClient();

        const {
          data: { user },
          error: userError,
        } = await supabase.auth.getUser();

        if (userError || !user) {
          router.replace("/login");
          return;
        }

        const { data: membership, error: membershipError } =
          await supabase
            .from("business_memberships")
            .select("business_id")
            .eq("user_id", user.id)
            .limit(1)
            .maybeSingle();

        if (membershipError) {
          throw membershipError;
        }

        if (membership) {
          router.replace("/dashboard");
          return;
        }

        if (active) {
          setForm((current) => ({
            ...current,
            email: user.email ?? "",
          }));
          setChecking(false);
        }
      } catch (err) {
        console.error(
          "[PayChase] Business onboarding check failed:",
          err
        );

        if (active) {
          setError(
            "We couldn't verify your account. Please refresh and try again."
          );
          setChecking(false);
        }
      }
    }

    checkAccount();

    return () => {
      active = false;
    };
  }, [router]);

  function updateForm(field: keyof BusinessForm, value: string) {
    setForm((current) => ({
      ...current,
      [field]: value,
    }));
  }

  async function handleSubmit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setError(null);

    if (form.name.trim().length < 2) {
      setError("Please enter your business name.");
      return;
    }

    setSaving(true);

    try {
      const supabase = createClient();

      const {
        data: { user },
        error: userError,
      } = await supabase.auth.getUser();

      if (userError || !user) {
        router.replace("/login");
        return;
      }

      const { error: insertError } = await supabase
        .from("businesses")
        .insert({
          owner_user_id: user.id,
          name: form.name.trim(),
          legal_name: form.legal_name.trim() || null,
          registration_number:
            form.registration_number.trim() || null,
          email: form.email.trim() || null,
          phone: form.phone.trim() || null,
          currency_code: "ZAR",
        });

      if (insertError) {
        throw insertError;
      }

      // The database trigger creates the owner's membership.
      router.replace("/dashboard");
      router.refresh();
    } catch (err) {
      console.error(
        "[PayChase] Business creation failed:",
        err
      );

      setError(
        "We couldn't create your business account. Please check your details and try again."
      );
    } finally {
      setSaving(false);
    }
  }

  if (checking) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-surface px-4">
        <div className="text-center">
          <Loader2 className="mx-auto h-8 w-8 animate-spin text-accent" />
          <p className="mt-3 text-sm text-slate-500">
            Checking your account...
          </p>
        </div>
      </div>
    );
  }

  return (
    <main className="flex min-h-screen items-center justify-center bg-surface px-4 py-10">
      <section className="w-full max-w-xl rounded-2xl border border-line bg-white p-6 shadow-card sm:p-9">
        <div className="mb-6 flex h-12 w-12 items-center justify-center rounded-xl bg-accent-soft">
          <Building2 className="h-6 w-6 text-accent" />
        </div>

        <h1 className="text-2xl font-bold tracking-tight text-navy">
          Set up your business
        </h1>

        <p className="mt-2 text-sm leading-6 text-slate-500">
          Tell us a little about your business. You can update
          these details later in your settings.
        </p>

        {error && (
          <div
            role="alert"
            className="mt-5 rounded-lg border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-700"
          >
            {error}
          </div>
        )}

        <form onSubmit={handleSubmit} className="mt-7 space-y-5">
          <div>
            <label htmlFor="business-name" className={labelClass}>
              Business name *
            </label>
            <input
              id="business-name"
              required
              minLength={2}
              maxLength={150}
              value={form.name}
              onChange={(e) => updateForm("name", e.target.value)}
              placeholder="e.g. Fakude Plumbing Services"
              className={inputClass}
              disabled={saving}
            />
          </div>

          <div>
            <label htmlFor="legal-name" className={labelClass}>
              Registered legal name
            </label>
            <input
              id="legal-name"
              maxLength={150}
              value={form.legal_name}
              onChange={(e) =>
                updateForm("legal_name", e.target.value)
              }
              placeholder="Optional"
              className={inputClass}
              disabled={saving}
            />
          </div>

          <div>
            <label htmlFor="registration-number" className={labelClass}>
              Company registration number
            </label>
            <input
              id="registration-number"
              maxLength={100}
              value={form.registration_number}
              onChange={(e) =>
                updateForm("registration_number", e.target.value)
              }
              placeholder="Optional"
              className={inputClass}
              disabled={saving}
            />
          </div>

          <div>
            <label htmlFor="business-email" className={labelClass}>
              Business email address
            </label>
            <input
              id="business-email"
              type="email"
              maxLength={255}
              value={form.email}
              onChange={(e) => updateForm("email", e.target.value)}
              placeholder="business@example.co.za"
              className={inputClass}
              disabled={saving}
            />
          </div>

          <div>
            <label htmlFor="business-phone" className={labelClass}>
              Business phone number
            </label>
            <input
              id="business-phone"
              type="tel"
              maxLength={30}
              value={form.phone}
              onChange={(e) => updateForm("phone", e.target.value)}
              placeholder="e.g. 082 123 4567"
              className={inputClass}
              disabled={saving}
            />
          </div>

          <div className="rounded-lg bg-surface px-4 py-3">
            <p className="text-xs text-slate-500">
              Business currency
            </p>
            <p className="mt-1 text-sm font-semibold text-navy">
              South African Rand (ZAR)
            </p>
          </div>

          <button
            type="submit"
            disabled={saving}
            className="flex w-full items-center justify-center gap-2 rounded-lg bg-navy px-4 py-3 text-sm font-semibold text-white transition hover:bg-navy-soft disabled:cursor-not-allowed disabled:opacity-60"
          >
            {saving && (
              <Loader2 className="h-4 w-4 animate-spin" />
            )}
            {saving ? "Creating business..." : "Create business account"}
          </button>
        </form>
      </section>
    </main>
  );
}
