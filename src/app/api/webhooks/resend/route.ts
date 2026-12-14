
import { NextRequest, NextResponse } from "next/server";
import { Resend } from "resend";

import { createAdminClient } from "@/lib/supabase/admin";

import type { SupabaseClient } from "@supabase/supabase-js";

export const runtime = "nodejs";

type ResendWebhookEvent = {
  type: string;
  created_at?: string;
  data: {
    email_id?: string;
    bounce?: {
      message?: string;
      type?: string;
      subType?: string;
    };
    reason?: string;
    [key: string]: unknown;
  };
};

type EmailMessage = {
  id: string;
  business_id: string;
  status: string;
};

function getDatabaseClient(): SupabaseClient<any> {
  return createAdminClient() as SupabaseClient<any>;
}

function getRequiredEnvironment(name: string): string {
  const value = process.env[name];

  if (!value?.trim()) {
    throw new Error(`Missing ${name}.`);
  }

  return value.trim();
}

function getEventDate(event: ResendWebhookEvent): string {
  if (event.created_at) {
    const date = new Date(event.created_at);

    if (!Number.isNaN(date.getTime())) {
      return date.toISOString();
    }
  }

  return new Date().toISOString();
}

function getFailureReason(event: ResendWebhookEvent): string {
  const bounceMessage = event.data.bounce?.message;

  if (typeof bounceMessage === "string" && bounceMessage.trim()) {
    return bounceMessage.trim();
  }

  if (
    typeof event.data.reason === "string" &&
    event.data.reason.trim()
  ) {
    return event.data.reason.trim();
  }

  return `Email provider event: ${event.type}`;
}

async function updateEmailStatus(
  supabase: SupabaseClient<any>,
  message: EmailMessage,
  event: ResendWebhookEvent,
  providerMessageId: string
): Promise<void> {
  const eventDate = getEventDate(event);

  switch (event.type) {
    case "email.sent": {
      await supabase
        .from("email_messages")
        .update({
          status: "sent",
          sent_at: eventDate,
          updated_at: new Date().toISOString(),
        })
        .eq("id", message.id)
        .in("status", ["queued", "sending", "unknown"]);

      break;
    }

    case "email.delivered": {
      const { error } = await supabase
        .from("email_messages")
        .update({
          status: "delivered",
          delivered_at: eventDate,
          updated_at: new Date().toISOString(),
        })
        .eq("id", message.id)
        .in("status", ["sent", "sending", "unknown"]);

      if (error) {
        throw new Error(
          `Unable to record email delivery: ${error.message}`
        );
      }

      await supabase
        .from("email_attempts")
        .update({
          status: "delivered",
          completed_at: eventDate,
        })
        .eq("email_message_id", message.id)
        .eq("provider_message_id", providerMessageId)
        .eq("status", "accepted");

      break;
    }

    case "email.bounced": {
      const failureReason = getFailureReason(event);

      const { error } = await supabase
        .from("email_messages")
        .update({
          status: "bounced",
          failed_at: eventDate,
          failure_reason: failureReason,
          updated_at: new Date().toISOString(),
        })
        .eq("id", message.id)
        .in("status", ["sent", "delivered", "sending", "unknown"]);

      if (error) {
        throw new Error(
          `Unable to record bounced email: ${error.message}`
        );
      }

      await supabase
        .from("email_attempts")
        .update({
          status: "permanent_failure",
          failure_code: "EMAIL_BOUNCED",
          failure_reason: failureReason,
          is_temporary_failure: false,
          completed_at: eventDate,
        })
        .eq("email_message_id", message.id)
        .eq("provider_message_id", providerMessageId)
        .eq("status", "accepted");

      break;
    }

    case "email.complained": {
      const { error } = await supabase
        .from("email_messages")
        .update({
          status: "complained",
          updated_at: new Date().toISOString(),
        })
        .eq("id", message.id)
        .neq("status", "complained");

      if (error) {
        throw new Error(
          `Unable to record email complaint: ${error.message}`
        );
      }

      break;
    }

    case "email.failed": {
      const failureReason = getFailureReason(event);

      const { error } = await supabase
        .from("email_messages")
        .update({
          status: "failed",
          failed_at: eventDate,
          failure_reason: failureReason,
          updated_at: new Date().toISOString(),
        })
        .eq("id", message.id)
        .in("status", ["queued", "sending", "unknown"]);

      if (error) {
        throw new Error(
          `Unable to record failed email: ${error.message}`
        );
      }

      break;
    }

    // These events are saved in the provider event history.
    // They do not change the main email status.
    case "email.delivery_delayed":
    case "email.opened":
    case "email.clicked":
      break;

    default:
      break;
  }
}

export async function POST(request: NextRequest) {
  let event: ResendWebhookEvent;
  let providerEventId: string;

  try {
    const apiKey = getRequiredEnvironment("RESEND_API_KEY");
    const webhookSecret = getRequiredEnvironment(
      "RESEND_WEBHOOK_SECRET"
    );

    const svixId = request.headers.get("svix-id");
    const svixTimestamp = request.headers.get("svix-timestamp");
    const svixSignature = request.headers.get("svix-signature");

    if (!svixId || !svixTimestamp || !svixSignature) {
      return NextResponse.json(
        { error: "Missing webhook signature headers." },
        { status: 400 }
      );
    }

    providerEventId = svixId;

    // Signature verification must use the original raw request body.
    const payload = await request.text();

    const resend = new Resend(apiKey);

    const verifiedEvent = await resend.webhooks.verify({
      payload,
      headers: {
        id: svixId,
        timestamp: svixTimestamp,
        signature: svixSignature,
      },
      webhookSecret,
    });

    event = verifiedEvent as unknown as ResendWebhookEvent;

    if (
      !event ||
      typeof event.type !== "string" ||
      !event.data ||
      typeof event.data !== "object"
    ) {
      return NextResponse.json(
        { error: "Invalid webhook event structure." },
        { status: 400 }
      );
    }
  } catch (error) {
    console.error("[PayChase] Resend webhook verification failed:", error);

    return NextResponse.json(
      { error: "Invalid webhook signature or configuration." },
      { status: 400 }
    );
  }

  try {
    const supabase = getDatabaseClient();

    const providerMessageId =
      typeof event.data.email_id === "string"
        ? event.data.email_id
        : null;

    let message: EmailMessage | null = null;

    if (providerMessageId) {
      const { data, error } = await supabase
        .from("email_messages")
        .select("id, business_id, status")
        .eq("provider", "resend")
        .eq("provider_message_id", providerMessageId)
        .maybeSingle();

      if (error) {
        throw new Error(
          `Unable to find the PayChase email: ${error.message}`
        );
      }

      message = data as EmailMessage | null;
    }

    // Save the provider event before processing it.
    const { data: insertedEvent, error: insertError } = await supabase
      .from("email_provider_events")
      .insert({
        business_id: message?.business_id ?? null,
        email_message_id: message?.id ?? null,
        provider: "resend",
        provider_event_id: providerEventId,
        provider_message_id: providerMessageId,
        event_type: event.type,
        payload: event,
      })
      .select("id, processed_at")
      .single();

    let providerEventRecord = insertedEvent;

    if (insertError) {
      // A duplicate event is expected when Resend retries a webhook.
      if (insertError.code !== "23505") {
        throw new Error(
          `Unable to save provider event: ${insertError.message}`
        );
      }

      const { data: existingEvent, error: lookupError } =
        await supabase
          .from("email_provider_events")
          .select("id, processed_at")
          .eq("provider", "resend")
          .eq("provider_event_id", providerEventId)
          .maybeSingle();

      if (lookupError || !existingEvent) {
        throw new Error(
          "Unable to retrieve the existing provider event."
        );
      }

      // Already processed. Acknowledge the duplicate safely.
      if (existingEvent.processed_at) {
        return NextResponse.json({
          received: true,
          duplicate: true,
        });
      }

      // An earlier attempt saved the event but did not finish processing.
      providerEventRecord = existingEvent;
    }

    if (!providerEventRecord) {
      throw new Error("Provider event record was not returned.");
    }

    if (!message) {
      // Keep this event unprocessed so it can be reconciled later.
      await supabase
        .from("email_provider_events")
        .update({
          processing_error:
            "No matching PayChase email was found for this Resend message ID.",
        })
        .eq("id", providerEventRecord.id);

      // The event is safely stored. Do not make Resend retry indefinitely.
      return NextResponse.json({
        received: true,
        matched: false,
      });
    }

    await updateEmailStatus(
      supabase,
      message,
      event,
      providerMessageId!
    );

    const { error: processedError } = await supabase
      .from("email_provider_events")
      .update({
        processed_at: new Date().toISOString(),
        processing_error: null,
      })
      .eq("id", providerEventRecord.id);

    if (processedError) {
      throw new Error(
        `Unable to mark provider event as processed: ${processedError.message}`
      );
    }

    return NextResponse.json({
      received: true,
      processed: true,
      eventType: event.type,
    });
  } catch (error) {
    console.error("[PayChase] Resend webhook processing failed:", error);

    return NextResponse.json(
      { error: "Webhook processing failed." },
      { status: 500 }
    );
  }
}
