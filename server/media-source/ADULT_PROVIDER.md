# TelaViva explicit-adult provider adapter

This adapter is deliberately separate from TMDB and from the general partner catalogue.

## Required server environment

- `ADULT_PROVIDER_API_URL`: HTTPS base URL supplied by the licensed vendor.
- `ADULT_PROVIDER_API_TOKEN`: private bearer token. Never expose it to the Flutter client.
- `ADULT_PROVIDER_BR_RIGHTS_CONFIRMED=true`: enable only after the signed agreement or vendor confirmation explicitly grants distribution in Brazil.

Until all three values are present, the endpoint returns an empty catalogue with `awaiting_licensed_provider`.

## Adapter contract

The server calls `GET {ADULT_PROVIDER_API_URL}/v1/catalog?territory=BR&type=movie|tv&page=1&query=...` with a Bearer token.

Expected JSON response:

```json
{
  "page": 1,
  "totalPages": 1,
  "items": [
    {
      "providerId": "vendor-owned-id",
      "title": "Licensed title",
      "type": "movie",
      "contentCategory": "explicit_adult",
      "rightsCleared": true,
      "territories": ["BR"],
      "posterUrl": "https://cdn.vendor.example/poster.jpg",
      "synopsis": "Description",
      "businessModels": ["SVOD"],
      "audioLanguages": ["pt-BR"],
      "subtitleLanguages": ["pt-BR"]
    }
  ]
}
```

Items are rejected unless they have a provider-owned ID, explicit-adult classification, a supported media type, confirmed rights, and BR in their territory list. Posters must use HTTPS. The adapter does not accept TMDB IDs and does not infer rights from metadata.

## Playback integration

This contract intentionally covers catalogue metadata only. Playback must be implemented against the vendor's actual playback/session API and DRM requirements after its technical documentation and credentials are supplied. Do not put vendor playback URLs or credentials in public catalogue responses, and do not enable the catalogue until Brazil rights are verified.
