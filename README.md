# PaySaathi — White-label Digital Services Platform

PaySaathi is evolving from a single-business recharge and bill-payment app into a multi-tenant, white-label SaaS platform.

## Product direction
- A platform owner can create separate business workspaces for customers.
- Each workspace has its own membership roles, brand name, logo URL, colours, support contacts and subscription record.
- A business owner can switch between workspaces they are explicitly a member of.
- Business owners and administrators have a separate tenant-scoped Business Admin page for team membership, support-ticket assignment and subscription status; they never receive the platform-wide admin console.
- Tenant staff have a separate Support Desk. They can see only tickets assigned to them, reply to customers and update ticket status inside their active workspace.
- Owners can add existing active PaySaathi accounts as tenant admins, staff or customers. Tenant admins can add staff or customers. New email invitations are not yet enabled.
- The signed-in workspace branding is applied on the shared PaySaathi web host; verified custom hostnames can resolve their public brand.
- Custom domain ownership can be verified through a server-side DNS TXT challenge. Automatic hostname routing and SSL provisioning are not yet enabled.
- The original public homepage (index.html) remains a separately maintained public marketing page and is intentionally preserved.

## Business owner discovery\n- The public homepage links to `business.html`, a detailed guide covering business workspace capabilities, onboarding, branding and purchase enquiries.\n- The guide includes an interactive business earnings estimator based only on owner-entered assumptions; it is explicitly not an earnings guarantee.\n- The guide includes a local-only brand customisation preview for business name, tagline and primary colour; it does not persist or apply settings to a tenant.\n- The guide clearly states that online subscription checkout, payment-verified activation, invoices, renewals and automatic custom-domain hosting/SSL are not yet live.\n\n## Current architecture
- Static web frontend: HTML, CSS and JavaScript
- Authentication, database and storage: Supabase
- PWA install/update shell and Android project
- Database migrations: supabase/migrations/

## Tenant data isolation status
- 29 operational tables have tenant ownership columns and restrictive tenant-isolation policies.
- Legacy rows in the migrated tables were backfilled and checked; the phase-one and phase-three FK validations passed.
- Database triggers assign the signed-in user's active tenant on supported inserts and reject explicit cross-tenant writes or tenant reassignment.
- These controls are a foundation, not a declaration of full commercial readiness. Existing permissive policies and every app workflow still need end-to-end review, especially admin/staff flows and archived data.
- Workspace plans currently create trial/subscription metadata. Owners retain access to workspace management after trial expiry, while operational tenant access and adding new members remain blocked. There is no live payment-provider checkout, recurring billing, dunning or automated paid-plan activation yet.
- Custom-domain TXT verification proves domain ownership only. Hosting routing, certificate provisioning and tenant-aware production DNS are not yet automated.

## Release boundary
Do not enable paid white-label customer onboarding or real-money multi-tenant use until tenant-aware admin operations, independent buyer onboarding, payment-provider integration, backup/restore drills, comprehensive cross-tenant read/write tests and independent security review are complete.

## Security principles
- Never put Supabase service-role/secret keys in browser code.
- Never store passwords, OTPs, payment credentials or provider secrets in source control.
- Financial balances and payment success must be controlled by trusted server-side logic and verified provider callbacks.
- Keep KYC and regulated financial features disabled until the appropriate licensed provider and compliance controls are configured.
- Enable Supabase leaked-password protection and review remaining SECURITY DEFINER/RLS advisor findings before production launch.


## Platform business control centre

Platform administrators can open `platform-businesses.html` from the main admin navigation to review business workspaces and manage subscription metadata. Access is checked server-side. This does not process payments or automatically activate paid subscriptions.


## Business enquiry pipeline

The public business guide can submit a business enquiry into `ps_business_enquiries`. Public access is insert-only under RLS; reading and updating enquiries is restricted to platform administrators through checked RPCs. The admin navigation links to `business-leads.html` for status and internal-note management.


## Business quotation preparation

Platform admins can prepare a printable, customer-specific quotation from a business enquiry. Amounts, GST rate and validity are entered manually; the preview can be printed or saved as PDF. It is a proposal only, is not automatically saved or emailed, and does not verify payment or activate a workspace.


### PaySaathi 1.3.1
- Fixed the missing **Prepare quote** action in the platform business enquiry table so admins can open the printable quotation generator.
