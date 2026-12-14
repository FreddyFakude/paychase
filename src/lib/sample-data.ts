// DEMO DATA ONLY. This file is replaced by real Supabase queries in a later phase.
// All amounts are in cents (R 485.00 = 48500).

import type {
  Business,
  CurrentUser,
  InvoiceSummary,
  JobSummary,
  MonthlyRevenue,
  NotificationItem,
  PaymentSummary,
  QuoteSummary,
  StatCardData,
} from "@/types/dashboard";

export const business: Business = {
  name: "Mokoena & Sons Contracting",
  location: "Pretoria, Gauteng",
};

export const currentUser: CurrentUser = {
  name: "Thabo Mokoena",
  firstName: "Thabo",
  role: "Owner",
};

export const todayLabel = "Tuesday, 24 November 2026";

export const notifications: NotificationItem[] = [
  {
    id: "n1",
    title: "Quote approved",
    detail: "Lindiwe Khumalo approved QUO-0147",
    time: "2 hours ago",
    tone: "green",
  },
  {
    id: "n2",
    title: "Payment received",
    detail: "R 4 925 deposit from Lindiwe Khumalo",
    time: "Yesterday",
    tone: "blue",
  },
  {
    id: "n3",
    title: "Invoice overdue",
    detail: "INV-2026-0089 is 14 days overdue",
    time: "Yesterday",
    tone: "red",
  },
];

export const stats: StatCardData[] = [
  {
    id: "revenue",
    label: "Total revenue",
    valueCents: 36_450_000,
    hint: "vs previous 6 months",
    change: { label: "+12.4%", direction: "up", good: true },
    tone: "navy",
  },
  {
    id: "outstanding",
    label: "Outstanding",
    valueCents: 9_482_000,
    hint: "vs last month",
    change: { label: "-4.1%", direction: "down", good: true },
    tone: "amber",
  },
  {
    id: "paid",
    label: "Paid this month",
    valueCents: 6_140_000,
    hint: "vs October",
    change: { label: "+8.7%", direction: "up", good: true },
    tone: "green",
  },
  {
    id: "overdue",
    label: "Overdue",
    valueCents: 1_835_000,
    hint: "invoices past due date",
    change: { label: "1 invoice", direction: "up", good: false },
    tone: "red",
  },
];

export const monthlyRevenue: MonthlyRevenue[] = [
  { month: "Jun", invoicedCents: 5_200_000, receivedCents: 4_150_000 },
  { month: "Jul", invoicedCents: 6_180_000, receivedCents: 5_520_000 },
  { month: "Aug", invoicedCents: 7_430_000, receivedCents: 6_390_000 },
  { month: "Sep", invoicedCents: 6_890_000, receivedCents: 7_040_000 },
  { month: "Oct", invoicedCents: 8_350_000, receivedCents: 7_210_000 },
  { month: "Nov", invoicedCents: 9_620_000, receivedCents: 6_140_000 },
];

export const recentQuotes: QuoteSummary[] = [
  {
    id: "q1",
    number: "QUO-0148",
    customer: "Naidoo Family",
    title: "Bathroom renovation, Centurion",
    totalCents: 4_865_000,
    status: "sent",
    date: "23 Nov",
  },
  {
    id: "q2",
    number: "QUO-0147",
    customer: "Lindiwe Khumalo",
    title: "Geyser replacement (150 L)",
    totalCents: 985_000,
    status: "approved",
    date: "22 Nov",
  },
  {
    id: "q3",
    number: "QUO-0146",
    customer: "Sandton Property Group",
    title: "Air-conditioning install, 6 units",
    totalCents: 7_490_000,
    status: "sent",
    date: "20 Nov",
  },
  {
    id: "q4",
    number: "QUO-0145",
    customer: "Fatima Patel",
    title: "Interior painting, 3 bedrooms",
    totalCents: 2_140_000,
    status: "draft",
    date: "19 Nov",
  },
  {
    id: "q5",
    number: "QUO-0144",
    customer: "Pieter van Rensburg",
    title: "Roof waterproofing",
    totalCents: 3_620_000,
    status: "declined",
    date: "17 Nov",
  },
];

export const recentInvoices: InvoiceSummary[] = [
  {
    id: "i1",
    number: "INV-2026-0092",
    customer: "Lindiwe Khumalo",
    totalCents: 985_000,
    paidCents: 492_500,
    dueDate: "01 Dec 2026",
    status: "partially_paid",
  },
  {
    id: "i2",
    number: "INV-2026-0091",
    customer: "Mpho Sithole",
    totalCents: 2_760_000,
    paidCents: 2_760_000,
    dueDate: "28 Nov 2026",
    status: "paid",
  },
  {
    id: "i3",
    number: "INV-2026-0090",
    customer: "Sandton Property Group",
    totalCents: 5_230_000,
    paidCents: 0,
    dueDate: "05 Dec 2026",
    status: "sent",
  },
  {
    id: "i4",
    number: "INV-2026-0089",
    customer: "Ayanda Zulu",
    totalCents: 1_835_000,
    paidCents: 0,
    dueDate: "10 Nov 2026",
    status: "overdue",
  },
  {
    id: "i5",
    number: "INV-2026-0087",
    customer: "Johan Botha",
    totalCents: 1_460_000,
    paidCents: 1_460_000,
    dueDate: "21 Nov 2026",
    status: "paid",
  },
];

export const recentPayments: PaymentSummary[] = [
  {
    id: "p1",
    customer: "Mpho Sithole",
    invoiceNumber: "INV-2026-0091",
    amountCents: 1_380_000,
    method: "EFT",
    kind: "Final payment",
    date: "23 Nov",
  },
  {
    id: "p2",
    customer: "Lindiwe Khumalo",
    invoiceNumber: "INV-2026-0092",
    amountCents: 492_500,
    method: "EFT",
    kind: "Deposit",
    date: "22 Nov",
  },
  {
    id: "p3",
    customer: "Johan Botha",
    invoiceNumber: "INV-2026-0087",
    amountCents: 1_460_000,
    method: "Card",
    kind: "Final payment",
    date: "21 Nov",
  },
  {
    id: "p4",
    customer: "Naledi Mahlangu",
    invoiceNumber: "INV-2026-0085",
    amountCents: 1_500_000,
    method: "EFT",
    kind: "Part-payment",
    date: "19 Nov",
  },
  {
    id: "p5",
    customer: "Thandi Ndaba",
    invoiceNumber: "INV-2026-0084",
    amountCents: 450_000,
    method: "Cash",
    kind: "Deposit",
    date: "18 Nov",
  },
];

export const upcomingJobs: JobSummary[] = [
  {
    id: "j1",
    title: "Bathroom tiling",
    customer: "Naidoo Family",
    area: "Centurion",
    when: "Today, 13:00",
    assignee: "Sipho D.",
    status: "in_progress",
  },
  {
    id: "j2",
    title: "Geyser replacement",
    customer: "Lindiwe Khumalo",
    area: "Midrand",
    when: "Wed 25 Nov, 08:00",
    assignee: "Sipho D.",
    status: "scheduled",
  },
  {
    id: "j3",
    title: "Air-conditioning install",
    customer: "Sandton Property Group",
    area: "Sandton",
    when: "Thu 26 Nov, 07:30",
    assignee: "Thabo M. + 2",
    status: "scheduled",
  },
  {
    id: "j4",
    title: "Roof leak repair",
    customer: "Kagiso Mathebula",
    area: "Pretoria East",
    when: "Fri 27 Nov, 09:00",
    assignee: "Sipho D.",
    status: "on_hold",
  },
];
