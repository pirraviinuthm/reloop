# ReLoop: Circular Materials Marketplace

ReLoop connects businesses that have leftover materials (cafes, tailors, workshops, factories) with makers, recyclers and community projects that can reuse them.

- **Course:** BIC31502 Creativity and Innovation, Universiti Tun Hussein Onn Malaysia (UTHM)
- **Main goal:** SDG 9, Industry, Innovation and Infrastructure (targets 9.3 and 9.4)
- **Also supports:** SDG 12, Responsible Consumption and Production
- **Live site:** _add your GitHub Pages / Netlify link here_
- **Walkthrough video:** _add your YouTube link here_

## Test accounts

ReLoop has two account types. A **member** can both list leftovers and claim materials, because most businesses are both a source and a user of leftovers. An **admin** moderates the platform.

The Sign in page has one-click buttons for these demo accounts:

| Account | Type | Email | Password |
|---|---|---|---|
| Kopi Sudut Cafe | Member | demosellerreloop@gmail.com | seller123 |
| Aisyah Rahman | Member | demobuyerreloop@gmail.com | buyer123 |
| Demo Admin | Admin | demoadminreloop@gmail.com | admin123 |

To show a full exchange, sign in as Kopi Sudut Cafe and list a material, then sign in as Aisyah Rahman and claim it. Members cannot order their own listings.

### What admins can do

Admins do not buy, sell or use ReLoop Academy. The database enforces this too. Their Admin portal has these tabs:

| Tab | Purpose |
|---|---|
| Dashboard | Totals, plus a "Needs attention" panel: open reports, orders waiting 3+ days, suspended members |
| Revenue | The 8% platform fee earned (collected orders) and pending, fees by month, and fee per order |
| Reports | Listings that members reported. The admin can view the listing, dismiss the report or remove the listing |
| Orders | Every order, filtered by status. Orders waiting too long are flagged, and open orders can be cancelled, which returns the stock. Collected or cancelled orders can be selected with checkboxes and deleted, one at a time or in bulk |
| Manage Users | Every account with its listings and orders. Members can be suspended (they can browse but not list, buy or claim) and reactivated. Members who requested account deletion (from their Profile) are flagged and can be deleted; members with open orders cannot be deleted until those orders are completed or cancelled |
| Moderate Listings | Listings grouped by material category in collapsible sections (with count and kg available), searchable by name, seller or area. Remove any listing |
| Wanted requests | Remove any wanted-board request |
| Analytics | Available material by type and top areas |

You can also try the site without an account: clear `url` and `key` in `config.js` and it runs in offline demo mode. In demo mode, data is saved in the browser only.

## Pages (23)

| Area | Pages |
|---|---|
| Browse | Home, Marketplace, Listing details, Seller profile, Material map, Wanted board |
| Buy | Shopping cart, Checkout, My orders, Saved items |
| Sell | List materials, My listings, Orders to approve |
| Impact & learning | Impact analytics, ReLoop Academy, Lesson |
| Account | Sign in / register, Forgot password, Profile |
| Management | Admin portal |
| Information | About, FAQ, Terms, Privacy |

## How the project meets the website requirements

| Requirement | How ReLoop meets it |
|---|---|
| UI: 10 or more pages | 23 pages (see the list above) |
| UI: design system | Custom token-based system following Material Design 3 principles: colour roles, rounded surfaces, elevation, state layers, light and dark themes |
| UI: accessibility | HTML landmarks (header, nav, main, footer), skip link, ARIA labels, visible keyboard focus, `prefers-reduced-motion`, fluid `clamp()` type, colour-contrast checked |
| UI: responsive | Desktop sidebar; mobile bottom navigation; layouts reflow from 360 px to wide screens |
| UX: navigation and feedback | Persistent sidebar, top bar and footer; hover and active states; loading skeletons; busy buttons; toasts; notification bell |
| Multimedia | SVG material icons, picked automatically from each listing's name (for example a bottle for PET bottles, a coffee bean for coffee grounds); animated "How ReLoop works?" explainer; optional embedded YouTube video (`video` in `config.js`); user-uploaded listing photos and avatars; interactive Impact analytics page: animated count-up hero, everyday CO₂ equivalents, a live impact calculator (material + slider), auto-generated insights, clickable Chart.js charts (filter by clicking a slice, open a listing by clicking its bubble), member levels and a top-sharers podium |
| Data: cloud database | Supabase (PostgreSQL): profiles, listings, wanted requests, orders, notifications, photo storage |
| Data: browser caching | `localStorage` (keys starting with `rl_`): cart, saved items, role, theme, marketplace view settings (demo mode also keeps listings and orders there) |
| External API | OpenStreetMap tiles through Leaflet, Nominatim address lookup, browser Geolocation, Supabase REST, Auth and Storage |
| Security | Supabase Auth (sign-up, sign-in, password reset); Row Level Security on every table; server-side checkout function that blocks self-orders and overselling; HTTPS through the hosting; no secret keys in the code (only the public publishable key) |
| Business: e-commerce flow | Browse, then cart, checkout with pickup slot, order tracking (Placed, Ready, Collected) and pickup code. Buyers can cancel an order until the seller approves it, and sellers can decline an order; the material goes back on the marketplace and the other person is notified with the reason. Reverse flow on the Wanted board: a member posts what they need, every member is notified, and anyone can offer to supply it; the requester gets the pickup place and time as a notification, marks it collected, and can mark the request fulfilled (it leaves the board) or remove it |
| Business: monetisation | 8% platform fee on paid orders, shown in the cart, at checkout and on every order, and tracked in the admin Revenue dashboard (payments are simulated in this prototype) |

## Running it

It is a static site with no build step.

1. Open `index.html` through any static server (for example the VS Code Live Server extension), or deploy the folder to GitHub Pages or Netlify.
2. To use your own database, create a Supabase project. Run the files in `supabase/` in number order in the SQL Editor. Then put your project URL and **publishable** key in `config.js`.

## Project structure

```
index.html        page shell
config.js         Supabase URL, publishable key, optional YouTube video ID
css/styles.css    all styles
js/app.js         the app (single-page, vanilla JavaScript)
supabase/         database setup and updates (run in order)
```

## Libraries and services

- [Supabase](https://supabase.com): database, auth and storage
- [Leaflet](https://leafletjs.com): map, with © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors
- [Chart.js](https://www.chartjs.org): impact charts