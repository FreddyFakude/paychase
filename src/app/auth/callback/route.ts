
import { NextResponse, type NextRequest } from "next/server";
import type { EmailOtpType } from "@supabase/supabase-js";
import { createClient } from "@/lib/supabase/server";

const ONBOARDING_PATH = "/onboarding/business";
const RESET_PASSWORD_PATH = "/reset-password";

const ALLOWED_DESTINATIONS = new Set([
  ONBOARDING_PATH,
  RESET_PASSWORD_PATH,
  "/dashboard",
]);

const ALLOWED_OTP_TYPES = new Set([
  "signup",
  "email",
  "recovery",
]);

export async function GET(request: NextRequest) {
  const { searchParams, origin } = new URL(request.url);

  const code = searchParams.get("code");
  const tokenHash = searchParams.get("token_hash");
  const type = searchParams.get("type");

  const providerError =
    searchParams.get("error_code") ??
    searchParams.get("error");

  const requestedNext = searchParams.get("next");

  let destination =
    requestedNext && ALLOWED_DESTINATIONS.has(requestedNext)
      ? requestedNext
      : ONBOARDING_PATH;

  if (type === "recovery") {
    destination = RESET_PASSWORD_PATH;
  }

  const isRecovery = destination === RESET_PASSWORD_PATH;

  const failureUrl = new URL(
    isRecovery ? "/forgot-password" : "/login",
    origin
  );

  failureUrl.searchParams.set("error", "link_expired");

  if (providerError) {
    return NextResponse.redirect(failureUrl);
  }

  try {
    const supabase = await createClient();

    if (
      tokenHash &&
      type &&
      ALLOWED_OTP_TYPES.has(type)
    ) {
      const { error } = await supabase.auth.verifyOtp({
        type: type as EmailOtpType,
        token_hash: tokenHash,
      });

      if (!error) {
        return NextResponse.redirect(
          new URL(destination, origin)
        );
      }
    } else if (code) {
      const { error } =
        await supabase.auth.exchangeCodeForSession(code);

      if (!error) {
        return NextResponse.redirect(
          new URL(destination, origin)
        );
      }
    }
  } catch (error) {
    console.error(
      "[PayChase] Authentication callback failed:",
      error
    );
  }

  return NextResponse.redirect(failureUrl);
}
