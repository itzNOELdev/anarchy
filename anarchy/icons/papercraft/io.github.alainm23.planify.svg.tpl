<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Planify</title>
  <desc>A checked sheet of paper fanned out over two cards, in the main color and the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="72" y="96" width="248" height="338" rx="26" fill="{{ icon_shadow }}" transform="translate(0 9) rotate(23 130 430)"/>
  <rect x="72" y="96" width="248" height="338" rx="26" fill="{{ icon_mark }}" transform="rotate(23 130 430)"/>
  <rect x="72" y="96" width="248" height="338" rx="26" fill="{{ icon_shadow }}" transform="translate(0 9) rotate(12 130 430)"/>
  <rect x="72" y="96" width="248" height="338" rx="26" fill="url(#main)" transform="rotate(12 130 430)"/>
  <rect x="66" y="76" width="256" height="364" rx="26" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="66" y="76" width="256" height="364" rx="26" fill="{{ icon_paper }}"/>
  <path d="M128 256L176 308L262 186" fill="none" stroke="{{ icon_on_paper }}" stroke-width="30" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="104" y="118" width="110" height="16" rx="8" fill="{{ icon_ink }}"/>
  <rect x="104" y="382" width="180" height="16" rx="8" fill="{{ icon_ink }}"/>
</svg>
