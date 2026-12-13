# Diagnóstico de reprodução do TelaViva

O serviço de mídia expõe eventos operacionais anônimos para ajudar a identificar falhas do player.

## Endpoint público de eventos

`POST /v1/telemetry/playback`

Eventos aceitos:
- `watch_load_started`
- `watch_load_failed`
- `player_source_selected`
- `player_source_switch`
- `player_source_failed`
- `player_all_sources_failed`
- `episode_changed`
- `trailer_selected`

Exemplo de corpo:

```json
{
  "event": "player_source_failed",
  "mediaType": "movie",
  "sourceId": "myembed"
}
```

O cliente não envia conta, ID/nome do título, e-mail, URL de vídeo, token ou identificador persistente do espectador. O servidor valida o evento e limita a 300 envios por minuto por processo.

## Consulta administrativa

`GET /v1/admin/telemetry/playback`

Requer `Authorization: Bearer ADMIN_TOKEN`. Retorna contagens por evento e fonte e os últimos 50 eventos sanitizados.

## Limitações

- As agregações ficam em memória e reiniciam quando o processo reinicia ou é redeployado.
- Os eventos também são enviados como JSON aos logs do serviço; retenção e pesquisa dependem do provedor de hospedagem.
- A instrumentação mede carregamento de título, seleção/troca de fonte e erros observáveis pelo aplicativo. Players em iframe de terceiros não expõem de forma confiável o instante exato em que o vídeo começa, buffering, bitrate, qualidade, áudio efetivo ou fim da reprodução.
- Portanto, `player_source_selected` não significa que o vídeo começou a tocar. Para métricas reais de início, rebuffering, bitrate e conclusão, o TelaViva precisará controlar a entrega HLS/DASH ou integrar SDK de player próprio e autorizado.
- O limite atual é adequado a uma primeira fase de instrumentação, não a uma operação de grande escala. Para escalar, usar armazenamento/telemetria dedicada com agregação, retenção e proteção contra abuso.
