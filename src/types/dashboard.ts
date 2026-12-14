
// Dashboard data types.
// All monetary amounts are stored as whole cents (integers).
// For example, R485.00 is stored as 48500.

export type QuoteStatus = "draft" | "sent" | "approved" | "declined";

export type InvoiceStatus =
  | "sent"
  | "partially_paid"
  | "paid"
  | "overdue";

export type JobStatus =
  | "scheduled"
  | "in_progress"
  | "on_hold";

export type PaymentMethod =
  | "EFT"
  | "Cash"
  | "Card"
  | "Other";

export type PaymentKind =
  | "Deposit"
  | "Part-payment"
  | "Final payment";

export interface Business {
  name: string;
  location: string;
}

export interface CurrentUser {
  name: string;
  firstName: string;
  role: string;
}

export interface NotificationItem {
  id: string;
  title: string;
  detail: string;
  time: string;
  tone: "green" | "blue" | "red";
}

// New summary card type for the real dashboard.
// Supports both monetary amounts and numerical values.
export interface DashboardStatCardData {
  id: string;
  label: string;
  value: number;
  valueType: "currency" | "number";
  hint?: string;
  tone: "navy" | "amber" | "green" | "red";
}

// Retained temporarily for compatibility with the existing
// demo summary cards while we update the dashboard components.
export interface StatCardData {
  id: string;
  label: string;
  valueCents: number;
  hint: string;
  change: {
    label: string;
    direction: "up" | "down";
    good: boolean;
  };
  tone: "navy" | "amber" | "green" | "red";
}

export interface MonthlyRevenue {
  month: string;
  invoicedCents: number;
  receivedCents: number;
}

export interface QuoteSummary {
  id: string;
  number: string;
  customer: string;
  title: string;
  totalCents: number;
  status: QuoteStatus;
  date: string;
}

export interface InvoiceSummary {
  id: string;
  number: string;
  customer: string;
  totalCents: number;
  paidCents: number;
  dueDate: string;
  status: InvoiceStatus;
}

export interface PaymentSummary {
  id: string;
  customer: string;
  invoiceNumber: string;
  amountCents: number;
  method: PaymentMethod;
  kind: PaymentKind;
  date: string;
}

export interface JobSummary {
  id: string;
  title: string;
  customer: string;
  area: string;
  when: string;
  assignee: string;
  status: JobStatus;
}
