FROM node:22-bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY package.json server.mjs adult-provider.mjs viewer-access.mjs partner-catalog.mjs rights-registry.mjs audio-tracks.mjs hls-validation.mjs source-discovery.mjs open-library-discovery.mjs stream-analysis.mjs streambetter-audio.mjs ./
COPY adult-provider.test.mjs audio-tracks.test.mjs audio-tracks.integration.test.mjs hls-validation.test.mjs partner-catalog.test.mjs rights-registry.test.mjs open-library-discovery.test.mjs stream-analysis.test.mjs source-discovery.test.mjs streambetter-audio.test.mjs ./
RUN npm run check && npm test
RUN mkdir -p /data /app/demo
RUN ffmpeg -hide_banner -loglevel error -y \
  -f lavfi -i "testsrc2=size=854x480:rate=24:duration=12" \
  -f lavfi -i "sine=frequency=880:sample_rate=48000:duration=12" \
  -shortest -c:v libx264 -preset ultrafast -crf 28 -pix_fmt yuv420p \
  -c:a aac -b:a 96k -f hls -hls_time 4 -hls_playlist_type vod \
  -hls_segment_filename /app/demo/segment_%03d.ts /app/demo/master.m3u8
ENV NODE_ENV=production DATA_DIR=/data DEMO_DIR=/app/demo PORT=8080
EXPOSE 8080
CMD ["npm", "start"]
