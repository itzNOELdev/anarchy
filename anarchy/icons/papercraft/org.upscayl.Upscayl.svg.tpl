<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Upscayl</title>
  <desc>A picture in squares on one side and smooth on the other, split by a handle in the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="url(#main)"/>
  <path d="M150 58H200V108H150ZM100 108H150V158H100ZM200 108H250V158H200ZM62 158H100V208H62ZM150 158H200V208H150ZM100 208H150V258H100ZM200 208H250V258H200ZM62 258H100V308H62ZM150 258H200V308H150ZM100 308H150V358H100ZM200 308H250V358H200ZM62 358H100V395Q80 380 72 358ZM150 358H200V408H150ZM100 408H150V446Q118 446 100 430ZM200 408H250V446H200Z" fill-rule="evenodd" fill="{{ icon_on_main }}" opacity=".6"/>
  <rect x="246" y="58" width="20" height="388" fill="{{ icon_on_main }}"/>
  <circle cx="256" cy="252" r="48" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <circle cx="256" cy="252" r="48" fill="{{ icon_mark }}"/>
  <path d="M242 230V274L216 252ZM270 230V274L296 252Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
</svg>
