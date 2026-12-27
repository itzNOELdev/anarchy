<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Network Displays</title>
  <desc>A monitor in the main color sending out a wireless signal.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M200 372H312L330 432H182Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <path d="M200 372H312L330 432H182Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
  <rect x="50" y="76" width="412" height="310" rx="23" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="50" y="76" width="412" height="310" rx="23" fill="{{ icon_paper }}"/>
  <rect x="76" y="102" width="360" height="258" rx="19" fill="url(#main)"/>
  <path d="M162.4 207.7A126 126 0 0 1 349.6 207.7" fill="none" stroke="{{ icon_on_main }}" stroke-width="24" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M198 239.8A78 78 0 0 1 314 239.8" fill="none" stroke="{{ icon_on_main }}" stroke-width="24" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="256" cy="288" r="24" fill="{{ icon_on_main }}"/>
</svg>
