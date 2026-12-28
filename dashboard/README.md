# dashboard

The live view of a session: a Vite + React app that polls the read API every 2 seconds. The design is in [the M4 spec](../docs/superpowers/specs/2026-08-09-m4-dashboard-design.md).

## Run it

You need [Bun](https://bun.sh), and `infra/pipeline` applied, since that stack holds the read API.

1. Install the dependencies:

   ```sh
   cd dashboard
   bun install
   ```

2. Get the API URL:

   ```sh
   terraform -chdir=../infra/pipeline output -raw api_invoke_url
   ```

3. Copy `.env.local.example` to `.env.local` and set `VITE_RELIC_API_URL` to that URL:

   ```sh
   cp .env.local.example .env.local
   ```

   The URL changes each time the pipeline is destroyed and applied again, so repeat steps 2 and 3 after every apply.

4. Start the dev server, and open the address it prints:

   ```sh
   bun run dev
   ```

## Test it

The tests run in jsdom with Vitest and need no AWS access:

```sh
bun run test         # once
bun run test:watch   # again on each change
```

Use `bun run test`, not `bun test`: the second one starts Bun's own test runner instead of Vitest.

`bun run lint` runs ESLint, and `bun run build` type-checks and builds the app.
