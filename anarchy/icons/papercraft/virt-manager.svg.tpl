<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Virtual Machine Manager</title>
  <desc>A manager window listing three virtual machines with running and paused states, drawn as layered paper in the theme's colors.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- Manager window. -->
    <rect x="72" y="76" width="368" height="360" rx="25" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
    <rect x="72" y="76" width="368" height="360" rx="25" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="4"/>
    <path d="M97 78h318a25 25 0 0 1 25 25v38H72v-38a25 25 0 0 1 25-25Z" fill="url(#main)"/>
    <circle cx="103" cy="112" r="6" fill="{{ icon_paper }}"/>
    <circle cx="124" cy="112" r="6" fill="{{ icon_paper }}" opacity=".72"/>
    <circle cx="145" cy="112" r="6" fill="{{ icon_paper }}" opacity=".45"/>
    <!-- Left navigation rail. -->
    <rect x="91" y="158" width="83" height="251" rx="13" fill="{{ icon_paper }}"/>
    <rect x="105" y="179" width="54" height="44" rx="9" fill="{{ icon_mark }}"/>
    <path d="M117 189h30v22h-30z" fill="{{ icon_body }}"/>
    <circle cx="122" cy="217" r="3" fill="{{ icon_main }}"/>
    <rect x="106" y="244" width="48" height="8" rx="4" fill="{{ icon_ink }}" opacity=".48"/>
    <rect x="106" y="264" width="39" height="8" rx="4" fill="{{ icon_ink }}" opacity=".3"/>
    <rect x="106" y="297" width="48" height="8" rx="4" fill="{{ icon_ink }}" opacity=".48"/>
    <rect x="106" y="317" width="39" height="8" rx="4" fill="{{ icon_ink }}" opacity=".3"/>
    <!-- Three VM cards, each shown as a small running monitor. -->
    <g>
      <rect x="190" y="158" width="229" height="73" rx="12" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
      <rect x="190" y="158" width="229" height="73" rx="12" fill="{{ icon_paper }}" stroke="{{ icon_edge }}" stroke-width="2"/>
      <rect x="205" y="173" width="51" height="39" rx="6" fill="{{ icon_body }}"/>
      <rect x="212" y="180" width="37" height="23" rx="3" fill="url(#main)"/>
      <path d="M225 212h11l4 6h-19z" fill="{{ icon_edge }}"/>
      <rect x="270" y="176" width="86" height="8" rx="4" fill="{{ icon_ink }}" opacity=".7"/>
      <rect x="270" y="194" width="62" height="7" rx="3.5" fill="{{ icon_ink }}" opacity=".35"/>
      <circle cx="390" cy="190" r="10" fill="{{ icon_main }}"/>

      <rect x="190" y="245" width="229" height="73" rx="12" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
      <rect x="190" y="245" width="229" height="73" rx="12" fill="{{ icon_paper }}" stroke="{{ icon_edge }}" stroke-width="2"/>
      <rect x="205" y="260" width="51" height="39" rx="6" fill="{{ icon_body }}"/>
      <rect x="212" y="267" width="37" height="23" rx="3" fill="{{ icon_mark }}"/>
      <path d="M225 299h11l4 6h-19z" fill="{{ icon_edge }}"/>
      <rect x="270" y="263" width="86" height="8" rx="4" fill="{{ icon_ink }}" opacity=".7"/>
      <rect x="270" y="281" width="62" height="7" rx="3.5" fill="{{ icon_ink }}" opacity=".35"/>
      <circle cx="390" cy="277" r="10" fill="{{ icon_mark }}"/>

      <rect x="190" y="332" width="229" height="73" rx="12" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
      <rect x="190" y="332" width="229" height="73" rx="12" fill="{{ icon_paper }}" stroke="{{ icon_edge }}" stroke-width="2"/>
      <rect x="205" y="347" width="51" height="39" rx="6" fill="{{ icon_body }}"/>
      <rect x="212" y="354" width="37" height="23" rx="3" fill="{{ icon_main_end }}"/>
      <path d="M225 386h11l4 6h-19z" fill="{{ icon_edge }}"/>
      <rect x="270" y="350" width="86" height="8" rx="4" fill="{{ icon_ink }}" opacity=".7"/>
      <rect x="270" y="368" width="62" height="7" rx="3.5" fill="{{ icon_ink }}" opacity=".35"/>
      <circle cx="390" cy="364" r="10" fill="{{ icon_main_end }}"/>
    </g>
  </g>
</svg>
