# AstroGear V7 — Local Google Demo Login

For the coursework presentation: extract to a new folder, run `Start-Store.cmd`, open http://localhost:5294/Account/Login, click **Continue with Google**, and select **Google Demo User**. No OAuth, Google Cloud project, credentials or HTTPS setup is required. The demo uses the existing customer cookie and database; no schema changes or migration are needed for this update.

The fixed local test account is shared by anyone using this development database. Use fictional delivery details. The demo is available only in Development mode from a loopback connection (localhost); do not expose the development server or share its database with real users. Real Google sign-in is not implemented in V7.

---

# AstroGear v2 — storefront refresh

This version builds on PhotoSetup. Extract to a new folder. Run `Test-Store.cmd` for isolated SQL smoke tests, then `Start-Store.cmd` to run the existing development database. Use the same SQL instance/database configuration as the previous AstroGear version. No new database migration is required for the storefront changes.

- Dark/light mode follows the browser preference initially and stores the explicit selection in localStorage.
- Arabic/English toggle persists in a cookie. Arabic uses Bootstrap RTL. The catalog (all 15 seeded product names/descriptions, six categories), customer login, registration, cart, checkout, receipt, about page, header and footer are bilingual. Search recognizes Arabic terms for seeded products. New admin-entered product content falls back to its stored language. Admin CRUD screens, technical validation text and the standalone photo credits page remain in English.
- Best sellers use total quantities in persisted OrderDetails, with deterministic tie-breaking and a top-four limit. Before any orders, clearly identified featured products are displayed instead. The section is visible on unfiltered Home only; filtering does not show unrelated featured products.
- The redundant category pills are removed; the search dropdown is the single category control.
- Expanded footer with working internal links and the original photo credits. No invented contact information.
- Previous photo downloader is preserved; product photo binaries are not bundled. The startup script attempts to download real photographs on first run.
- No .NET SDK or SQL Server available in the authoring environment; live build, SQL execution, OAuth and visual browser test are not verified. See `docs/V2-CHECKS.txt` for performed checks and the manual checklist.

---

# AstroGear — WDT astronomy equipment store

ASP.NET Core MVC (.NET 8), Entity Framework Core, SQL Server and Bootstrap. This is a revision of the original WDT-SQL-Checkout project, not a replacement from scratch.

## Quick start (Windows)

1. Extract to a new folder. Do not overwrite the old project.
2. Make sure SQL Server (SQLEXPRESS) is Running and the .NET 8 SDK is installed.
3. Double-click `Start-Store.cmd`. This builds and launches the project directly, bypassing the Visual Studio SelfHostWebServer error. Open http://localhost:5294 when it says Now listening on.
4. The startup scripts automatically cache the real product photos from Wikimedia Commons on first run. Internet access is needed for this first download. Valid cached JPEGs are reused on later runs, even offline. If a download fails, the original remote URL remains available in the browser, with a placeholder if that also fails. You can retry with `Download-Photos.cmd`. The ZIP itself does not contain the photographs.
5. To execute real build/HTTP/SQL tests on your own computer, close the store and double-click `Test-Store.cmd`. It creates an isolated test database and writes test-results logs. It does not delete any database.

This version fixes the three CS1061 Razor references, the incorrect Home-to-cart/product action links, and simplifies Visual Studio to a single Project launch profile. It includes a standard `.sln` file. No actual build or runtime test was possible in the editing environment.

## What changed

- Home replaces Shop in the navigation bar, with category shortcuts and a cart item counter.
- Six astronomy categories and 15 demo products, each with a real equipment photograph URL, attribution and description. Photo files are not embedded in the ZIP; the startup scripts automatically cache them locally. Some are vintage equipment or DIY reference designs. Prices are illustrative EGP, not live offers. Catalog search, category filtering, product detail pages, add-to-cart, quantity controls, removal and server-calculated totals.
- Customer registration and email/password login using ASP.NET Core's PasswordHasher; customer and admin roles remain distinct. Google login is a clearly labeled local simulation with a fixed demo customer.
- Exactly two checkout paths: guest checkout and logged-in checkout (including the local Google demo user). Both can manually enter or change delivery data. For a registered customer, the first saved phone and first saved address are the defaults; later edits affect the order and do not overwrite the original defaults. The local demo account supplies only a fictional name and email.
- Cart and CartItem are two ordinary C# classes serialized into server-side ASP.NET Session, backed by AddDistributedMemoryCache. They are not EF entities or SQL tables. The cart stays in the current browser when a guest signs in, and is cleared on logout or successful checkout. Temporary cart data is lost on process restart or after two hours of inactivity. The latest receipt link is likewise session-based.
- Orders and delivery snapshots persist in SQL Server. Customer-to-address becomes one-to-many, so a registered customer's changed delivery address does not require a duplicate customer or overwrite an earlier order. Original admin CRUD is retained except the obsolete SQL cart pages.
- Updated migration and model snapshot, ERD (`docs/ERD.svg`), and manual acceptance test checklist (`docs/TEST-CHECKLIST.md`).

## Run locally

Requirements: Visual Studio with ASP.NET and web development workload (or .NET 8 SDK) and SQL Server Express. For a full SDK installation, the original project uses EF Core 8.0.34.

1. Extract this ZIP to a local folder. Open `WDT-SQL-Checkout.sln` (or `online_store/online_store.csproj` if opening the solution fails).
2. Ensure SQL Server Express is running. Default development connection: `Server=.\SQLEXPRESS;Database=wdt_astrostore;Trusted_Connection=True;TrustServerCertificate=True`.
3. **Back up any existing database before starting this version.** The new migration drops the old Carts and CartItems tables, so old temporary carts are intentionally discarded. Existing customer, order, product and payment records are retained by the migration. Reverting the migration is deliberately blocked because carts cannot be recovered and the new model permits multiple addresses. Restore a pre-upgrade backup to revert.
4. Start the single `AstroGear` profile in Visual Studio, run `Start-Store.cmd`, or execute:

```powershell
dotnet restore online_store/online_store.csproj
dotnet build online_store/online_store.csproj
dotnet run --project online_store/online_store.csproj --launch-profile AstroGear
```

Open http://localhost:5294. Development mode applies migrations and seeds the demo catalog on startup. Seeding adds missing demo products and categories without overwriting existing prices. If you delete demo data or want your own catalog, set the environment variable `Database__SeedDemoData=false` or change the non-secret development setting.

The development fallback is a generic local SQL Express instance and NEW database `wdt_astrostore`, not your laptop name or a tracked JSON connection string. Existing user secrets or environment variables override it. If a previous secret still points to the old database, remove it with `dotnet user-secrets remove --project online_store/online_store.csproj "ConnectionStrings:DefaultConnection"`, or explicitly set a new database. Never remove a shared team connection without agreement. If SQL Server uses a different instance, configure a connection using user secrets:

```powershell
dotnet user-secrets set --project online_store/online_store.csproj "ConnectionStrings:DefaultConnection" 'Server=.\SQLEXPRESS;Database=wdt_astrostore_custom;Trusted_Connection=True;TrustServerCertificate=True'
```

To enable the existing admin login, choose your own password:

```powershell
dotnet user-secrets set --project online_store/online_store.csproj "Admin:Password" 'ChooseYourOwnStrongPassword'
```

Open http://localhost:5294/Admin. The project does not include a hardcoded admin password. For customer checkout, simply register from the website. No Google credentials are needed for email/password login or guest checkout.

## Continue with Google (Demo Login)

1. Start the store normally with `Start-Store.cmd`.
2. Open http://localhost:5294/Account/Login.
3. Select **Continue with Google**, then **Google Demo User**.
4. The server creates or reuses `google-demo@astrostore.example` in Customers using a reserved demo identifier in the existing GoogleSubject column. It sets the normal Customer authentication cookie and returns to the previous local page (or Home). No actual Google data is collected and no password is created.
5. Sign out normally from the navigation bar.

The demo identity is server-defined; no arbitrary emails, user IDs or roles can be submitted. It cannot link an existing password account. The login POST uses the existing antiforgery validation and rate limiter. The normal email/password login remains independent. Temporary carts stay in the same session while a guest signs in. No database migration is required for V7.

## Files to explain to the doctor

| File | Purpose |
|---|---|
| `Models/Cart.cs`, `Models/CartItem.cs` | Two temporary data classes; no SQL tables |
| `Models/GuestCartStore.cs` | Session memory cache serialization, product lookups, cart count |
| `Program.cs` | SQL connection, session/memory cache, cookies and rate limiting |
| `Controllers/AccountController.cs` | Customer login, registration, local Google demo and logout |
| `Controllers/ShopController.cs` | Add/update cart, both checkout paths, create order and receipt |
| `Models/AppDbContext.cs` | Only the eight persistent entity sets |
| `Models/StoreSeed.cs` | Demo products, categories, payment methods |
| `Migrations/20261216110000_MemoryCartAndCustomerAccounts.cs` | Upgrade to the new model |
| `docs/ERD.svg` | New database and temporary cart relationships |

## Public deployment notes

The existing Dockerfile remains available. Configure an accessible SQL Server and HTTPS. Use environment variables `ConnectionStrings__DefaultConnection`, `Database__ApplyMigrations`, `Database__SeedDemoData`, `Admin__Password` as appropriate. Persist data protection keys using `DataProtection__KeysPath` if needed. The local demo is not available in Production mode. The in-process cart is designed for a single application instance, not distributed production hosting.

## Verification and limitations

The source, model changes, photo source manifest, routing, migration and archive structure have been statically reviewed. The editing environment did not provide .NET SDK, SQL Server, working outbound downloads, so a compile, actual migration, browser test, local photo download and live local demo login have not been completed here. Run `Test-Store.cmd` for actual integration checks, and use `docs/TEST-CHECKLIST.md` for manual browser and Google checks. The script is supplied but has not been executed here. For a shared database, supply a common SQL Server connection through user secrets or environment variables. Local SQL Express on each PC creates independent orders, not a shared database. This coursework application uses demo payment choices; it does not charge cards. The memory-backed session is non-locking; concurrent cart writes from multiple tabs may result in last-write-wins behavior. Use sequential cart actions in the demo. Duplicate order submissions are guarded by the unique SQL checkout token.

## V3 — Order tracking and delivery estimate
New checkout orders receive an estimated delivery date five calendar days after the UTC order date (demo assumption). Admin > Orders > Update tracking changes the date and status. The migration adds two columns only; existing orders are marked Placed and have no estimated date until updated. Back up the database before upgrades. Guests must save the private tracking code on the receipt. Signed-in customers can see their own order history. Tracking codes grant access to a limited order summary; do not share them. No courier integration, GPS, or automatic delivery guarantee.
