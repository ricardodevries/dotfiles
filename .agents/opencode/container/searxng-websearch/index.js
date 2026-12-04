// OpenCode closed the request for built-in SearXNG support as "not planned".
// This plugin registers SearXNG through the WebSearch API.
// https://github.com/anomalyco/opencode/issues/58406

const PROVIDER_ID = "searxng";
const DEFAULT_LIMIT = 8;
const REQUEST_TIMEOUT_MS = 20_000;

function serverUrl(ctx) {
  const raw = String(ctx.options?.url ?? process.env.SEARXNG_URL ?? "").trim();

  if (!raw) {
    return null;
  }

  const withScheme = /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//.test(raw) ? raw : "http://" + raw;

  return withScheme.replace(/\/+$/, "");
}

function parseDate(value) {
  if (!value) {
    return undefined;
  }

  const iso = String(value)
    .trim()
    .replace(" ", "T")
    .replace(/([+-]\d{2})(\d{2})$/, "$1:$2");

  const ms = Date.parse(iso);

  return Number.isFinite(ms) ? ms : undefined;
}

export default {
  id: PROVIDER_ID,
  async setup(ctx) {
    const server = serverUrl(ctx);
    if (!server) return;

    await ctx.websearch.transform((editor) => {
      editor.add({
        id: PROVIDER_ID,
        name: "SearXNG",
        async execute(input, { signal }) {
          const url = new URL(`${server}/search`);

          url.searchParams.set("q", input.query);
          url.searchParams.set("format", "json");
          url.searchParams.set("safesearch", "0");

          const response = await fetch(url, {
            headers: { Accept: "application/json" },
            signal: AbortSignal.any([signal, AbortSignal.timeout(REQUEST_TIMEOUT_MS)]),
          });

          if (!response.ok) {
            throw new Error(`SearXNG search failed: HTTP ${response.status}`);
          }

          const body = await response.json();

          return (body.results ?? [])
            .slice(0, DEFAULT_LIMIT)
            .map((item) => {
              const published = parseDate(item.publishedDate) ?? parseDate(item.pubdate);

              return {
                url: item.url,
                ...(item.title ? { title: item.title } : {}),
                ...(item.content ? { content: item.content } : {}),
                time: published !== undefined ? { published } : {},
              };
            });
        },
      });
    });
  },
};
