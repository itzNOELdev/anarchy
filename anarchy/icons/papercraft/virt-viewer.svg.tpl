<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Remote Viewer</title>
  <desc>A guest desktop shown inside a raised monitor, with a remote cursor and connection cue, in the theme's colors.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- Monitor shell. -->
    <rect x="75" y="78" width="362" height="292" rx="25" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
    <rect x="75" y="78" width="362" height="292" rx="25" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="4"/>
    <rect x="97" y="100" width="318" height="244" rx="14" fill="{{ icon_paper }}"/>
    <path d="M111 100h290a14 14 0 0 1 14 14v25H97v-25a14 14 0 0 1 14-14Z" fill="{{ icon_mark }}"/>
    <circle cx="122" cy="120" r="5" fill="{{ icon_paper }}"/>
    <circle cx="141" cy="120" r="5" fill="{{ icon_paper }}" opacity=".72"/>
    <circle cx="160" cy="120" r="5" fill="{{ icon_paper }}" opacity=".45"/>
    <!-- Guest desktop: a side panel, a window and a live image. -->
    <rect x="112" y="157" width="78" height="168" rx="9" fill="{{ icon_body }}"/>
    <circle cx="151" cy="184" r="17" fill="{{ icon_shadow }}"/>
    <circle cx="151" cy="180" r="17" fill="url(#main)"/>
    <rect x="128" y="215" width="46" height="8" rx="4" fill="{{ icon_ink }}" opacity=".75"/>
    <rect x="128" y="234" width="34" height="8" rx="4" fill="{{ icon_ink }}" opacity=".4"/>
    <rect x="207" y="157" width="189" height="168" rx="10" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
    <rect x="207" y="157" width="189" height="168" rx="10" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
    <rect x="221" y="171" width="161" height="92" rx="5" fill="url(#main)"/>
    <path d="M221 251 263 208l27 27 21-19 71 47v14H221Z" fill="{{ icon_mark }}"/>
    <rect x="224" y="280" width="102" height="8" rx="4" fill="{{ icon_ink }}" opacity=".58"/>
    <rect x="224" y="298" width="145" height="8" rx="4" fill="{{ icon_ink }}" opacity=".32"/>
    <!-- Stand and base. -->
    <path d="M222 370h68l16 43H206Z" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
    <path d="M222 370h68l16 43H206Z" fill="{{ icon_edge }}"/>
    <rect x="169" y="407" width="174" height="22" rx="11" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
    <rect x="169" y="407" width="174" height="22" rx="11" fill="url(#main)"/>
    <!-- Pointer entering the guest window from the remote side. -->
    <path d="m347 270 42 43-20 1-10 19-16-63Z" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
    <path d="m347 270 42 43-20 1-10 19-16-63Z" fill="{{ icon_paper }}" stroke="{{ icon_edge }}" stroke-width="3" stroke-linejoin="round"/>
  </g>
</svg>
