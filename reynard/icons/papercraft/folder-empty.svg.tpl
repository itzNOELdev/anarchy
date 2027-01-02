<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Empty Folder</title>
  <desc>An open folder with nothing inside: a back with its tab, a recessed empty interior, and a slightly open front flap, each with a hard shadow, on a transparent background.</desc>
  <defs>
    <linearGradient id="front" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_folder }}"/>
      <stop offset="1" stop-color="{{ icon_folder_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -260)">
  <!-- Back of the folder with its tab; one hard shadow, matching folder.svg.tpl. -->
  <path d="M84 118Q84 98 104 98H196Q206 98 212 106L226 126H408Q428 126 428 146V392Q428 412 408 412H104Q84 412 84 392Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M84 118Q84 98 104 98H196Q206 98 212 106L226 126H408Q428 126 428 146V392Q428 412 408 412H104Q84 412 84 392Z" fill="{{ icon_folder_back }}"/>
  <!-- Recessed empty cavity with no paper inside. -->
  <rect x="108" y="164" width="296" height="118" rx="14" fill="{{ icon_shadow }}" opacity=".24"/>
  <path d="M188 206H324" fill="none" stroke="{{ icon_shadow }}" stroke-width="10" stroke-linecap="round" stroke-dasharray="22 20" opacity=".32"/>
  <!-- Slightly open front flap. -->
  <path d="M66 266Q66 244 88 244H424Q446 244 446 266L424 394Q420 412 402 412H110Q92 412 88 394Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M66 266Q66 244 88 244H424Q446 244 446 266L424 394Q420 412 402 412H110Q92 412 88 394Z" fill="url(#front)"/>
  <rect x="118" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
