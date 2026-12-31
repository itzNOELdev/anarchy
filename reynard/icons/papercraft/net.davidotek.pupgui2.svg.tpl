<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>ProtonUp-Qt</title>
  <desc>An arrow pointing up in the main color through an atom, on a paper disc.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M256 206A156 56 0 0 1 256 318A156 56 0 0 1 256 206ZM256 224A138 38 0 0 0 256 300A138 38 0 0 0 256 224Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <path d="M256 88L364 214H304V390Q304 404 290 404H222Q208 404 208 390V214H148Z" fill-rule="evenodd" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" stroke-width="12" stroke-linejoin="round" transform="translate(0 9)"/>
  <path d="M256 88L364 214H304V390Q304 404 290 404H222Q208 404 208 390V214H148Z" fill-rule="evenodd" fill="url(#main)" stroke="url(#main)" stroke-width="12" stroke-linejoin="round"/>
</svg>
