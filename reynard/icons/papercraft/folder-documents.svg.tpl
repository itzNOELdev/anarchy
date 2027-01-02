<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Documents</title>
  <desc>A folder with two written sheets of paper standing out of it.</desc>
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
  <rect x="196" y="92" width="200" height="240" rx="14" fill="{{ icon_shadow }}" transform="translate(0 6) rotate(7 290 210)"/>
  <rect x="196" y="92" width="200" height="240" rx="14" fill="{{ icon_paper }}" transform="rotate(7 290 210)"/>
  <rect x="318" y="128" width="48" height="14" rx="7" fill="{{ icon_ink }}" transform="rotate(7 290 210)"/>
  <rect x="318" y="160" width="48" height="14" rx="7" fill="{{ icon_ink }}" transform="rotate(7 290 210)"/>
  <rect x="118" y="82" width="212" height="250" rx="14" fill="{{ icon_shadow }}" transform="translate(0 6) rotate(-5 240 210)"/>
  <rect x="118" y="82" width="212" height="250" rx="14" fill="{{ icon_paper }}" transform="rotate(-5 240 210)"/>
  <rect x="146" y="112" width="104" height="22" rx="11" fill="url(#front)" transform="rotate(-5 240 210)"/>
  <rect x="146" y="156" width="156" height="14" rx="7" fill="{{ icon_ink }}" transform="rotate(-5 240 210)"/>
  <rect x="146" y="186" width="156" height="14" rx="7" fill="{{ icon_ink }}" transform="rotate(-5 240 210)"/>
  <rect x="146" y="216" width="156" height="14" rx="7" fill="{{ icon_ink }}" transform="rotate(-5 240 210)"/>
  <rect x="146" y="246" width="110" height="14" rx="7" fill="{{ icon_ink }}" transform="rotate(-5 240 210)"/>
  <!-- Front of the folder, lower than a plain one's to show what is inside. -->
  <rect x="84" y="288" width="344" height="134" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="288" width="344" height="134" rx="20" fill="url(#front)"/>
  <rect x="112" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
