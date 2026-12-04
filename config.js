// ReLoop configuration. Paste your Supabase project values here (Project Settings > API).
// The publishable (anon) key is designed to be public; your data is protected by the Row Level Security
// rules in the supabase/ folder. Never put the secret "service_role" key in this file.
// Leave url and key empty to run in offline demo mode (data saved in the browser only).
window.RELOOP = {
  url: 'https://orhfharbpxahzyaxjeya.supabase.co',
  key: 'sb_publishable_vW5WEleYjkdN1eIQ8goo6Q_f1d3f7Gm',
  // YouTube video ID of your walkthrough/pitch video, e.g. for https://youtu.be/AbC123xyz use 'AbC123xyz'.
  // When set, the "How ReLoop works?" section on the home page embeds it. Empty shows the animated explainer.
  video: '',
  // Public contact address shown in the footer, About, FAQ, Terms and Privacy pages. Use a team inbox, not a personal one.
  contactEmail: 'demoadminreloop@gmail.com',
  // Quick sign-in buttons on the Sign in page (for showing the lecturer). Use accounts that already exist
  // in Supabase. A role's button only appears when both its email and password are filled in.
  // Note: anything in this file is public once the site is online, so use throwaway demo accounts only.
  // Every member can both list leftovers and claim materials; two members let you show a full exchange.
  demoAccounts: {
    user1: { name: 'Kopi Sudut Cafe', note: 'Member: lists leftovers', email: 'demosellerreloop@gmail.com', password: 'seller123' },
    user2: { name: 'Aisyah Rahman',   note: 'Member: claims materials', email: 'demobuyerreloop@gmail.com',  password: 'buyer123' },
    admin: { name: 'Admin',           note: 'Moderate the platform',    email: 'demoadminreloop@gmail.com',  password: 'admin123' }
  }
};
