<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Proton Mail</title>
  <desc>Proton Mail's envelope, folded from the main color and the highlight, on a paper tile.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M130 152Q130 136 144 148L256 240L368 148Q382 136 382 152V350Q382 366 366 366H146Q130 366 130 350Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M130 152Q130 136 144 148L256 240L368 148Q382 136 382 152V350Q382 366 366 366H146Q130 366 130 350Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M382 152V350Q382 366 366 366H312V214L368 148Q382 136 382 152Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <path d="M130 178L236 268Q256 284 276 268L312 238V214L256 260L130 156Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".35"/>
</svg>
