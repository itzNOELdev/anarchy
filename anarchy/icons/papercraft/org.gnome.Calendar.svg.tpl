<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Calendar</title>
  <desc>A sheet of a calendar in paper with a header in the main color and today in the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="68" y="74" width="376" height="368" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="68" y="74" width="376" height="368" rx="28" fill="{{ icon_paper }}"/>
  <path d="M68 108Q68 74 102 74H410Q444 74 444 108V168H68Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M156 52V104M356 52V104" fill="none" stroke="{{ icon_shadow }}" stroke-width="16" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 5)"/>
  <path d="M156 52V104M356 52V104" fill="none" stroke="{{ icon_ink }}" stroke-width="16" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="200" cy="224" r="13" fill="{{ icon_ink }}"/>
  <circle cx="256" cy="224" r="13" fill="{{ icon_ink }}"/>
  <circle cx="312" cy="224" r="13" fill="{{ icon_ink }}"/>
  <circle cx="368" cy="224" r="13" fill="{{ icon_ink }}"/>
  <circle cx="144" cy="298" r="13" fill="{{ icon_ink }}"/>
  <circle cx="200" cy="298" r="13" fill="{{ icon_ink }}"/>
  <circle cx="284" cy="312" r="36" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
  <circle cx="284" cy="312" r="36" fill="{{ icon_mark }}"/>
  <circle cx="368" cy="298" r="13" fill="{{ icon_ink }}"/>
  <circle cx="144" cy="372" r="13" fill="{{ icon_ink }}"/>
  <circle cx="200" cy="372" r="13" fill="{{ icon_ink }}"/>
</svg>
