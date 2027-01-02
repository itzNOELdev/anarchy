<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Notes</title>
  <desc>A folder with a ring-bound notebook and a pencil standing out of it.</desc>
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
  <rect x="112" y="98" width="232" height="240" rx="14" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <rect x="112" y="98" width="232" height="240" rx="14" fill="{{ icon_paper }}"/>
  <path d="M112 140V112Q112 98 126 98H330Q344 98 344 112V140Z" fill="url(#front)"/>
  <path d="M150 82V116" fill="none" stroke="{{ icon_ink }}" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M190 82V116" fill="none" stroke="{{ icon_ink }}" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M228 82V116" fill="none" stroke="{{ icon_ink }}" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M266 82V116" fill="none" stroke="{{ icon_ink }}" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M306 82V116" fill="none" stroke="{{ icon_ink }}" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="140" y="166" width="176" height="14" rx="7" fill="{{ icon_ink }}"/>
  <rect x="140" y="198" width="176" height="14" rx="7" fill="{{ icon_ink }}"/>
  <rect x="140" y="230" width="176" height="14" rx="7" fill="{{ icon_ink }}"/>
  <rect x="140" y="262" width="110" height="14" rx="7" fill="{{ icon_ink }}"/>
  <path d="M366 136L385 92L404 136V330H366Z" fill="{{ icon_shadow }}" transform="translate(0 6) rotate(5 385 200)"/>
  <path d="M366 136L385 92L404 136V330H366Z" fill="{{ icon_paper }}" transform="rotate(5 385 200)"/>
  <path d="M366 136H404V330H366Z" fill="{{ icon_orange }}" transform="rotate(5 385 200)"/>
  <path d="M378 108L385 92L392 108Z" fill="{{ icon_contrast }}" transform="rotate(5 385 200)"/>
  <!-- Front of the folder, lower than a plain one's to show what is inside. -->
  <rect x="84" y="288" width="344" height="134" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="288" width="344" height="134" rx="20" fill="url(#front)"/>
  <rect x="112" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
