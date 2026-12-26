<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Resources</title>
  <desc>A gauge in paper with its scale in the main color and red, and a needle.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M256 58A198 198 0 0 1 454 256V396Q454 436 414 436H98Q58 436 58 396V256A198 198 0 0 1 256 58Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M256 58A198 198 0 0 1 454 256V396Q454 436 414 436H98Q58 436 58 396V256A198 198 0 0 1 256 58Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M124 285.3A134 134 0 0 1 374.3 199.1" fill="none" stroke="url(#main)" stroke-width="44" stroke-linecap="butt" stroke-linejoin="round"/>
  <path d="M374.3 199.1A134 134 0 0 1 388 285.3" fill="none" stroke="{{ icon_red }}" stroke-width="44" stroke-linecap="butt" stroke-linejoin="round"/>
  <path d="M256 262L346 176" fill="none" stroke="{{ icon_shadow }}" stroke-width="20" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 7)"/>
  <path d="M256 262L346 176" fill="none" stroke="{{ icon_ink }}" stroke-width="20" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="256" cy="262" r="30" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <circle cx="256" cy="262" r="30" fill="{{ icon_contrast }}"/>
  <rect x="104" y="378" width="116" height="18" rx="9" fill="{{ icon_ink }}" opacity=".6"/>
  <circle cx="380" cy="388" r="14" fill="{{ icon_mark }}"/>
  <circle cx="340" cy="388" r="14" fill="{{ icon_mark }}"/>
</svg>
