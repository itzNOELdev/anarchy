<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Recordings</title>
  <desc>A folder with a microphone standing out of it.</desc>
  <defs>
    <linearGradient id="front" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_folder }}"/>
      <stop offset="1" stop-color="{{ icon_folder_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -260)">
  <!-- Back of the folder with its tab; one hard shadow, as Hype's slides. -->
  <path d="M84 118Q84 98 104 98H196Q206 98 212 106L226 126H408Q428 126 428 146V392Q428 412 408 412H104Q84 412 84 392Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M84 118Q84 98 104 98H196Q206 98 212 106L226 126H408Q428 126 428 146V392Q428 412 408 412H104Q84 412 84 392Z" fill="{{ icon_folder_back }}"/>
  <!-- What is inside. -->
  <path d="M168 172V194Q168 270 256 270Q344 270 344 194V172" fill="none" stroke="{{ icon_shadow }}" stroke-width="20" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 6)"/>
  <path d="M168 172V194Q168 270 256 270Q344 270 344 194V172" fill="none" stroke="{{ icon_paper }}" stroke-width="20" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="200" y="72" width="112" height="172" rx="56" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <rect x="200" y="72" width="112" height="172" rx="56" fill="{{ icon_paper }}"/>
  <path d="M226 112H286M226 140H286M226 168H286" fill="none" stroke="{{ icon_contrast }}" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M200 186H312V188Q312 244 256 244Q200 244 200 188Z" fill="{{ icon_orange }}"/>
  <rect x="246" y="262" width="20" height="40" rx="0" fill="{{ icon_paper }}"/>
  <!-- Front of the folder, lower than a plain one's to show what is inside. -->
  <rect x="84" y="288" width="344" height="134" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="288" width="344" height="134" rx="20" fill="url(#front)"/>
  <rect x="112" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
