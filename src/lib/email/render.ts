
import "server-only";

export type RenderEmailInput = {
  emailType: "quote" | "invoice" | "payment_reminder";
  businessName: string;
  customerName?: string | null;
  greeting?: string | null;
  message?: string | null;
  signature?: string | null;
  documentNumber?: string | null;
  amountCents?: number | null;
  dueDate?: string | null;
  actionUrl: string;
  actionLabel?: string;
};

export type RenderedEmail = {
  html: string;
  text: string;
};

function escapeHtml(value: string): string {
  return value
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#039;");
}

function formatZAR(amountCents: number): string {
  if (!Number.isSafeInteger(amountCents)) {
    throw new Error("The email amount must be a valid integer in cents.");
  }

  return new Intl.NumberFormat("en-ZA", {
    style: "currency",
    currency: "ZAR",
  }).format(amountCents / 100);
}

function formatDate(value: string): string {
  const date = new Date(value);

  if (Number.isNaN(date.getTime())) {
    throw new Error("The email contains an invalid date.");
  }

  return new Intl.DateTimeFormat("en-ZA", {
    day: "numeric",
    month: "long",
    year: "numeric",
    timeZone: "Africa/Johannesburg",
  }).format(date);
}

function validateActionUrl(value: string): string {
  try {
    const url = new URL(value);

    if (url.protocol !== "https:" && url.protocol !== "http:") {
      throw new Error("Unsupported URL protocol.");
    }

    return url.toString();
  } catch {
    throw new Error("A valid HTTP or HTTPS action URL is required.");
  }
}

function getDefaultGreeting(
  customerName?: string | null
): string {
  const name = customerName?.trim();

  return name ? `Hello ${name},` : "Hello,";
}

function getDefaultMessage(
  emailType: RenderEmailInput["emailType"]
): string {
  switch (emailType) {
    case "quote":
      return "Please find your quotation details below. You can review the quotation using the link provided.";
    case "invoice":
      return "Your invoice is ready. Please review the details and use the link below to view your invoice.";
    case "payment_reminder":
      return "This is a friendly reminder that payment is outstanding. Please review the details below.";
  }
}

function getDefaultActionLabel(
  emailType: RenderEmailInput["emailType"]
): string {
  switch (emailType) {
    case "quote":
      return "View quotation";
    case "invoice":
      return "View invoice";
    case "payment_reminder":
      return "View payment details";
  }
}

function getDocumentLabel(
  emailType: RenderEmailInput["emailType"]
): string {
  switch (emailType) {
    case "quote":
      return "Quotation";
    case "invoice":
      return "Invoice";
    case "payment_reminder":
      return "Outstanding invoice";
  }
}

function buildDetails(input: RenderEmailInput): Array<[string, string]> {
  const details: Array<[string, string]> = [];

  if (input.documentNumber?.trim()) {
    details.push(["Document number", input.documentNumber.trim()]);
  }

  if (input.amountCents !== undefined && input.amountCents !== null) {
    details.push(["Amount", formatZAR(input.amountCents)]);
  }

  if (input.dueDate?.trim()) {
    details.push(["Due date", formatDate(input.dueDate)]);
  }

  return details;
}

export function renderPayChaseEmail(
  input: RenderEmailInput
): RenderedEmail {
  const businessName = input.businessName.trim();

  if (!businessName) {
    throw new Error("A business name is required.");
  }

  const actionUrl = validateActionUrl(input.actionUrl);
  const greeting = input.greeting?.trim() || getDefaultGreeting(input.customerName);
  const message = input.message?.trim() || getDefaultMessage(input.emailType);
  const signature = input.signature?.trim() || businessName;
  const actionLabel =
    input.actionLabel?.trim() || getDefaultActionLabel(input.emailType);
  const documentLabel = getDocumentLabel(input.emailType);
  const details = buildDetails(input);

  const safeBusinessName = escapeHtml(businessName);
  const safeGreeting = escapeHtml(greeting);
  const safeMessage = escapeHtml(message);
  const safeSignature = escapeHtml(signature);
  const safeActionLabel = escapeHtml(actionLabel);
  const safeActionUrl = escapeHtml(actionUrl);

  const detailsHtml = details.length
    ? `
      <table role="presentation" width="100%" cellpadding="0" cellspacing="0"
        style="border-collapse:collapse;margin:24px 0;">
        ${details
          .map(
            ([label, value]) => `
              <tr>
                <td style="padding:10px 0;color:#64748b;border-bottom:1px solid #e2e8f0;">
                  ${escapeHtml(label)}
                </td>
                <td align="right" style="padding:10px 0;color:#142b50;font-weight:600;border-bottom:1px solid #e2e8f0;">
                  ${escapeHtml(value)}
                </td>
              </tr>
            `
          )
          .join("")}
      </table>
    `
    : "";

  const detailsText = details.length
    ? details.map(([label, value]) => `${label}: ${value}`).join("\n")
    : "";

  const html = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>${escapeHtml(documentLabel)} from ${safeBusinessName}</title>
</head>
<body style="margin:0;padding:0;background-color:#f1f5f9;font-family:Arial,Helvetica,sans-serif;color:#334155;">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0"
    style="background-color:#f1f5f9;padding:32px 16px;">
    <tr>
      <td align="center">
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0"
          style="max-width:600px;background-color:#ffffff;border-radius:12px;overflow:hidden;">
          <tr>
            <td style="padding:28px 32px;background-color:#142b50;">
              <h1 style="margin:0;color:#ffffff;font-size:22px;font-weight:700;">
                ${safeBusinessName}
              </h1>
            </td>
          </tr>
          <tr>
            <td style="padding:32px;">
              <p style="margin:0 0 20px;font-size:16px;line-height:1.6;">
                ${safeGreeting}
              </p>
              <p style="margin:0 0 20px;font-size:15px;line-height:1.7;color:#475569;">
                ${safeMessage}
              </p>
              ${detailsHtml}
              <table role="presentation" cellpadding="0" cellspacing="0" style="margin:28px 0;">
                <tr>
                  <td style="background-color:#16a36a;border-radius:7px;">
                    <a href="${safeActionUrl}"
                      style="display:inline-block;padding:14px 24px;color:#ffffff;text-decoration:none;font-size:15px;font-weight:600;">
                      ${safeActionLabel}
                    </a>
                  </td>
                </tr>
              </table>
              <p style="margin:28px 0 6px;font-size:15px;line-height:1.6;color:#475569;">
                Kind regards,
              </p>
              <p style="margin:0;font-size:15px;font-weight:600;color:#142b50;">
                ${safeSignature}
              </p>
            </td>
          </tr>
          <tr>
            <td style="padding:20px 32px;background-color:#f8fafc;border-top:1px solid #e2e8f0;">
              <p style="margin:0;font-size:12px;line-height:1.6;color:#94a3b8;text-align:center;">
                This email was sent by ${safeBusinessName} using PayChase.
              </p>
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;

  const textParts = [
    businessName,
    "",
    greeting,
    "",
    message,
    "",
    detailsText,
    "",
    `${actionLabel}: ${actionUrl}`,
    "",
    "Kind regards,",
    signature,
    "",
    `This email was sent by ${businessName} using PayChase.`,
  ].filter((part) => part !== "");

  return {
    html,
    text: textParts.join("\n"),
  };
}
