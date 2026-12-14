# PayChase

**Quote. Manage. Invoice. Get Paid.**

PayChase is a mobile-friendly business management platform designed for South African contractors and tradespeople. It aims to simplify business operations by bringing customer management, quotations, job tracking, invoicing and payment management into one platform.

The goal is to help small contracting businesses spend less time on administration and more time growing their businesses.

## Project Overview

Small contracting businesses often manage customers, quotations, invoices and payments across different tools and spreadsheets.

PayChase aims to bring these processes together in one workspace, allowing contractors to manage the journey from a customer enquiry to a completed job and settled invoice.

**Target users:**

- Plumbers
- Electricians
- Builders
- Painters
- Roofers
- Air-conditioning installers
- Maintenance contractors

## Core Modules

The platform is being developed around the following modules:

| Module    | Description                                          |
| --------- | ---------------------------------------------------- |
| Dashboard | Business overview, revenue and outstanding balances. |
| Customers | Customer records and contact management.             |
| Quotes    | Create, manage and share professional quotations.    |
| Jobs      | Track jobs, schedules, assignments and progress.     |
| Invoices  | Create invoices and monitor outstanding amounts.     |
| Payments  | Record deposits, instalments and final payments.     |
| Expenses  | Track business expenses and supporting documents.    |
| Reports   | Monitor business performance and financial activity. |
| Settings  | Manage business information and preferences.         |

## Technology Stack

PayChase is built using modern web technologies.

### Frontend

- Next.js 16
- React 19
- TypeScript
- Tailwind CSS 4
- Lucide React

### Backend and Database

- Supabase
- PostgreSQL
- Supabase Authentication
- Supabase Storage
- Row Level Security (RLS)

### Email

- Resend

### Development Tools

- Node.js
- npm
- ESLint
- Git and GitHub

## Application Architecture

The application uses Next.js for the frontend and server-side functionality, with Supabase providing authentication, database and storage services.

Business data is designed around business-level membership and access controls to support secure multi-tenant operations.

## Project Structure

```text
paychase/
├── public/
├── src/
│   ├── app/
│   │   ├── (app)/
│   │   │   ├── customers/
│   │   │   ├── dashboard/
│   │   │   ├── expenses/
│   │   │   ├── invoices/
│   │   │   ├── jobs/
│   │   │   ├── payments/
│   │   │   ├── quotes/
│   │   │   ├── reports/
│   │   │   └── settings/
│   │   └── ...
│   ├── components/
│   ├── lib/
│   └── types/
├── supabase/
│   └── migrations/
├── .gitignore
├── package.json
├── package-lock.json
├── next.config.ts
├── tsconfig.json
└── README.md
```

## Getting Started

Follow these instructions to set up PayChase on your local machine.

### Prerequisites

Make sure you have installed:

- Node.js
- npm
- Git
- A Supabase account

### 1. Clone the repository

```bash
git clone https://github.com/FreddyFakude/paychase.git
```

### 2. Navigate to the project

```bash
cd paychase
```

### 3. Install dependencies

```bash
npm install
```

### 4. Configure environment variables

Create a `.env.local` file in the root directory.

Add your Supabase configuration:

```env
NEXT_PUBLIC_SUPABASE_URL=your_supabase_project_url
NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY=your_supabase_publishable_key
```

Replace the placeholder values with your actual Supabase project credentials.

**Important:** Never commit `.env.local` or expose private API keys, database passwords or service-role credentials in your repository.

### 5. Configure the database

Create or use a Supabase project and apply the SQL migration files located in:

```text
supabase/migrations/
```

Apply migrations in chronological order.

### 6. Start the development server

```bash
npm run dev
```

Open the application in your browser:

```text
http://localhost:3000
```

## Available Scripts

| Command            | Description                                              |
| ------------------ | -------------------------------------------------------- |
| `npm run dev`      | Starts the development server.                           |
| `npm run build`    | Builds the production application.                       |
| `npm run start`    | Starts the production server.                            |
| `npm run lint`     | Runs ESLint.                                             |
| `npx tsc --noEmit` | Checks TypeScript types without generating output files. |

## Database and Financial Considerations

PayChase is designed with financial accuracy and data security in mind.

Key design considerations include:

- South African Rand (ZAR) as the initial currency.
- Monetary values stored using integer cents in application calculations.
- Business-level data separation.
- Role-based access control.
- Supabase Row Level Security.
- Secure customer approval links.
- Payment tracking and audit history.
- Private document storage.

## Development Status

PayChase is an actively developed software project.

The development focus is on establishing the application foundation, authentication, business onboarding, database structure and core business management workflows.

Features and modules are being developed progressively.

## Project Vision

The long-term vision is to provide South African contractors and small businesses with an affordable, practical and reliable platform to manage their daily business operations.

**PayChase: Quote. Manage. Invoice. Get Paid.**

---

Developed by **Freddy Fakude**.
