import { defineConfig } from "cf/config";

// `python3 build.py && npx cf deploy ./public` publishes the site.
export default defineConfig({
  worker: {
    name: "salah-site",
    compatibilityDate: "2026-12-01",
    assets: { htmlHandling: "drop-trailing-slash" },
    domains: ["salah.mutahhir.dev"],
  },
});
