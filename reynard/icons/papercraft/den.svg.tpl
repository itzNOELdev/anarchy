<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Settings</title>
  <desc>Den's interlocking settings mark on a paper panel, with a hard shadow; its colors follow the active theme.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
    <!-- Den's mark from its installed hicolor SVG, simplified to its single silhouette. -->
    <path id="den-mark" d="M0 584V666H250V584ZM0 84V166H416V84ZM416 750V666H750V584H416V500H334V750ZM166 250V334H0V416H166V500H250V250ZM750 416V334H334V416ZM500 250H584V166H750V84H584V0H500Z"/>
  </defs>
  <g transform="translate(256 256) scale(1.178) translate(-256 -256)">
    <!-- A squared paper sheet, lifted by one hard shadow. -->
    <rect x="80" y="76" width="352" height="360" rx="23" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
    <rect x="80" y="76" width="352" height="360" rx="23" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="4"/>
    <rect x="104" y="100" width="304" height="312" rx="23" fill="{{ icon_paper }}"/>
    <!-- The settings mark is a raised piece, not a flat app glyph. -->
    <g transform="translate(39 47) scale(1.7) translate(58.88 58.88) scale(.18432)">
      <use href="#den-mark" fill="{{ icon_shadow }}" transform="translate(0 22)"/>
      <use href="#den-mark" fill="url(#main)"/>
    </g>
    <circle cx="368" cy="144" r="11" fill="{{ icon_mark }}"/>
    <circle cx="368" cy="144" r="4" fill="{{ icon_paper }}"/>
  </g>
</svg>
