<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Ignition</title>
  <desc>A launch button in the main color with a rocket in paper, on a striped plate.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="384" rx="40" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="384" rx="40" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M92 88H156L92 152ZM204 88H268L92 264V200ZM420 412H356L420 348ZM308 412H244L420 236V300ZM316 88H380L352 116H288ZM92 312L120 284V348L92 376ZM196 412H132L160 384H224ZM420 188L392 216V152L420 124Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <circle cx="256" cy="250" r="140" fill="{{ icon_contrast }}"/>
  <circle cx="256" cy="250" r="118" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <circle cx="256" cy="250" r="118" fill="url(#main)"/>
  <path d="M318 188C282 186 252 200 234 228L206 232L186 256L216 260L246 290L250 320L274 300L278 272C306 254 320 224 318 188Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <path d="M318 188C282 186 252 200 234 228L206 232L186 256L216 260L246 290L250 320L274 300L278 272C306 254 320 224 318 188Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <circle cx="276" cy="230" r="13" fill="{{ icon_mark }}"/>
  <path d="M208 276C190 284 188 304 186 320C202 318 222 316 230 298Z" fill-rule="evenodd" fill="{{ icon_orange }}"/>
</svg>
