<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Audacity</title>
  <desc>A pair of headphones around a sound wave: the band pale, the ear cups in the main color and the wave in the highlight, with a hard shadow.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- Their silhouette, as one hard shadow, as Hype's slides. -->
    <g transform="translate(0 8)">
      <path d="M112 296V256A144 144 0 0 1 400 256V296" fill="none" stroke="{{ icon_shadow }}" stroke-width="36"/>
      <rect x="80" y="268" width="72" height="136" rx="28" fill="{{ icon_shadow }}"/>
      <rect x="360" y="268" width="72" height="136" rx="28" fill="{{ icon_shadow }}"/>
      <path d="M192 304V352M224 264V392M256 228V428M288 264V392M320 304V352" fill="none" stroke="{{ icon_shadow }}" stroke-width="20" stroke-linecap="round"/>
    </g>
    <!-- The band. -->
    <path d="M112 296V256A144 144 0 0 1 400 256V296" fill="none" stroke="{{ icon_paper }}" stroke-width="36"/>
    <!-- The ear cups. -->
    <rect x="80" y="268" width="72" height="136" rx="28" fill="url(#main)"/>
    <rect x="360" y="268" width="72" height="136" rx="28" fill="url(#main)"/>
    <!-- The wave. -->
    <path d="M192 304V352M224 264V392M256 228V428M288 264V392M320 304V352" fill="none" stroke="{{ icon_mark }}" stroke-width="20" stroke-linecap="round"/>
  </g>
</svg>
