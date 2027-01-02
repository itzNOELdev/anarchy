<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Warren</title>
  <desc>A dark window with another machine's desktop in it, and the pointer driving it, each piece with a hard shadow.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <!-- The window; one hard shadow, as Hype's slides. -->
  <rect x="44" y="66" width="424" height="372" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="44" y="66" width="424" height="372" rx="28" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <!-- The machine it is connected to, by name. -->
  <circle cx="84" cy="103" r="11" fill="{{ icon_mark }}"/>
  <rect x="110" y="93" width="120" height="20" rx="10" fill="{{ icon_ink }}" opacity=".6"/>
  <!-- That machine's desktop: a window and a dock. -->
  <rect x="78" y="140" width="356" height="264" rx="16" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="78" y="140" width="356" height="264" rx="16" fill="url(#main)"/>
  <rect x="102" y="164" width="120" height="84" rx="10" fill="{{ icon_paper }}"/>
  <rect x="196" y="368" width="120" height="16" rx="8" fill="{{ icon_shadow }}" opacity=".35"/>
  <!-- The pointer driving it from here. -->
  <g transform="translate(262 204)" stroke-width="16" stroke-linejoin="round">
    <path d="M0 0V146L36 112L62 166L94 151L68 98H118Z" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" transform="translate(0 7)"/>
    <path d="M0 0V146L36 112L62 166L94 151L68 98H118Z" fill="{{ icon_paper }}" stroke="{{ icon_paper }}"/>
  </g>
</svg>
