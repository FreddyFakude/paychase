
"use client";

import { useEffect, useState, type FormEvent } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { CheckCircle2, Loader2 } from "lucide-react";

import { createClient } from "@/lib/supabase/client";
import {
  AuthAlert,
  AuthShell,
  authButtonClass,
} from "@/components/auth/AuthShell";
import { PasswordInput } from "@/components/auth/PasswordInput";
import {
  PasswordStrength,
  evaluatePassword,
} from "@/components/auth/PasswordStrength";

export default function ResetPasswordPage() {
  const router = useRouter();

  const [checking, setChecking] = useState(true);
  const [loading, setLoading] = useState(false);
  const [formError, setFormError] = useState<string | null>(null);
  const [password, setPassword] = useState("");
  const [confirm, setConfirm] = useState("");
  const [success, setSuccess] = useState(false);

  useEffect(() => {
    let active = true;

    async function checkRecoverySession() {
      const supabase = createClient();

      const {
        data: { user },
        error,
      } = await supabase.auth.getUser();

      if (!active) return;

      if (error || !user) {
        router.replace("/forgot-password?error=link_expired");
        return;
      }

      setChecking(false);
    }

    checkRecoverySession();

    return () => {
      active = false;
    };
  }, [router]);

  async function handleSubmit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setFormError(null);

    if (!evaluatePassword(password).acceptable) {
      setFormError(
        "Choose a password that meets all the minimum password requirements."
      );
      return;
    }

    if (password !== confirm) {
      setFormError("Your passwords do not match.");
      return;
    }

    setLoading(true);

    try {
      const supabase = createClient();

      const { error } = await supabase.auth.updateUser({
        password,
      });

      if (error) {
        setFormError(
          "We couldn't update your password. Your reset link may have expired. Please request a new one."
        );
        setLoading(false);
        return;
      }

      await supabase.auth.signOut();

      setSuccess(true);
      setLoading(false);
    } catch {
      setFormError(
        "Something went wrong. Please try again."
      );
      setLoading(false);
    }
  }

  if (checking) {
    return (
      <main className="flex min-h-screen items-center justify-center bg-slate-50 px-5">
        <div className="text-center">
          <Loader2 className="mx-auto h-8 w-8 animate-spin text-[#3985E8]" />
          <p className="mt-3 text-sm text-slate-500">
            Verifying your password reset link...
          </p>
        </div>
      </main>
    );
  }

  if (success) {
    return (
      <AuthShell
        title="Password updated"
        subtitle="Your PayChase password has been changed successfully."
        footer={
          <Link
            href="/login"
            className="font-semibold text-[#3985E8] hover:underline"
          >
            Return to sign in
          </Link>
        }
      >
        <div className="text-center">
          <CheckCircle2
            className="mx-auto h-12 w-12 text-[#16A36A]"
            aria-hidden="true"
          />

          <p className="mt-4 text-sm leading-6 text-slate-600">
            You can now sign in using your new password.
          </p>
        </div>
      </AuthShell>
    );
  }

  return (
    <AuthShell
      title="Choose a new password"
      subtitle="Create a new password for your PayChase account."
      footer={
        <Link
          href="/login"
          className="font-semibold text-[#3985E8] hover:underline"
        >
          Return to sign in
        </Link>
      }
    >
      <form onSubmit={handleSubmit} className="space-y-5">
        {formError && <AuthAlert message={formError} />}

        <div>
          <label
            htmlFor="password"
            className="mb-1.5 block text-sm font-medium text-slate-700"
          >
            New password
          </label>

          <PasswordInput
            id="password"
            name="password"
            autoComplete="new-password"
            placeholder="Create a new password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            disabled={loading}
            className="w-full rounded-lg border border-slate-200 bg-white px-4 py-3 pr-12 text-sm text-[#142B50] outline-none transition placeholder:text-slate-400 focus:border-[#3985E8] focus:ring-2 focus:ring-[#3985E8]/15"
          />

          <PasswordStrength password={password} />
        </div>

        <div>
          <label
            htmlFor="confirm"
            className="mb-1.5 block text-sm font-medium text-slate-700"
          >
            Confirm new password
          </label>

          <PasswordInput
            id="confirm"
            name="confirm"
            autoComplete="new-password"
            placeholder="Enter your new password again"
            value={confirm}
            onChange={(e) => setConfirm(e.target.value)}
            disabled={loading}
            className="w-full rounded-lg border border-slate-200 bg-white px-4 py-3 pr-12 text-sm text-[#142B50] outline-none transition placeholder:text-slate-400 focus:border-[#3985E8] focus:ring-2 focus:ring-[#3985E8]/15"
          />
        </div>

        <button
          type="submit"
          disabled={loading}
          className={authButtonClass}
        >
          {loading ? (
            <>
              <Loader2
                className="h-4 w-4 animate-spin"
                aria-hidden="true"
              />
              Updating password...
            </>
          ) : (
            "Update password"
          )}
        </button>
      </form>
    </AuthShell>
  );
}
