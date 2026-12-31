<svg xmlns="http://www.w3.org/2000/svg" width="1280" height="720" viewBox="0 0 1280 720" font-family="JetBrainsMono Nerd Font" xml:space="preserve">
  <defs>
    <linearGradient id="border" gradientUnits="userSpaceOnUse" x1="72" y1="42" x2="732" y2="704">
      <stop offset="0" stop-color="{{ active_border }}"/>
      <stop offset="1" stop-color="{{ active_border_end }}"/>
    </linearGradient>
  </defs>
  <!-- The bar -->
  <rect x="74" y="11" width="13" height="13" fill="{{ foreground }}" rx="3"/>
  <text x="104" y="23" font-size="14" fill="{{ foreground }}" fill-opacity="0.6">2</text>
  <text x="128" y="23" font-size="14" fill="{{ foreground }}" fill-opacity="0.6">3</text>
  <text x="152" y="23" font-size="14" fill="{{ foreground }}" fill-opacity="0.6">4</text>
  <text x="176" y="23" font-size="14" fill="{{ foreground }}" fill-opacity="0.6">5</text>
  <text x="640" y="23" font-size="14" fill="{{ foreground }}" text-anchor="middle">Sunday 14:40</text>
  <text x="1118" y="23" font-size="15" fill="{{ foreground }}" text-anchor="middle">&#xf00af;</text>
  <text x="1145" y="23" font-size="15" fill="{{ foreground }}" text-anchor="middle">&#xf057e;</text>
  <text x="1172" y="23" font-size="15" fill="{{ foreground }}" text-anchor="middle">&#xf0928;</text>
  <text x="1199" y="23" font-size="15" fill="{{ foreground }}" text-anchor="middle">&#xf0079;</text>
  <!-- The editor -->
  <rect x="72" y="42" width="660" height="662" fill="{{ background }}" stroke="url(#border)" stroke-width="3"/>
  <rect x="73" y="405" width="658" height="30" fill="{{ lighter_background }}"/>
  <path d="M147.0 276V594" stroke="{{ muted }}" stroke-opacity="0.6"/>
  <path d="M192.6 436V562" stroke="{{ muted }}" stroke-opacity="0.6"/>
  <rect x="86" y="278" width="3" height="92" fill="{{ green }}"/>
  <rect x="86" y="502" width="3" height="60" fill="{{ cyan }}"/>
  <text x="126" y="74" font-size="17" fill="{{ muted }}" text-anchor="end">1</text>
  <text x="146.0" y="74" font-size="19"><tspan fill="{{ muted }}"># Organised chaos: a tidy desk for untidy work</tspan></text>
  <text x="126" y="106" font-size="17" fill="{{ muted }}" text-anchor="end">2</text>
  <text x="146.0" y="106" font-size="19"><tspan fill="{{ magenta }}">from</tspan><tspan fill="{{ foreground }}"> dataclasses </tspan><tspan fill="{{ magenta }}">import</tspan><tspan fill="{{ foreground }}"> dataclass</tspan></text>
  <text x="126" y="138" font-size="17" fill="{{ muted }}" text-anchor="end">3</text>
  <text x="126" y="170" font-size="17" fill="{{ muted }}" text-anchor="end">4</text>
  <text x="146.0" y="170" font-size="19"><tspan fill="{{ orange }}">COLORS</tspan><tspan fill="{{ foreground }}"> = </tspan><tspan fill="{{ muted }}">[</tspan><tspan fill="{{ green }}">"red"</tspan><tspan fill="{{ foreground }}">, </tspan><tspan fill="{{ green }}">"green"</tspan><tspan fill="{{ foreground }}">, </tspan><tspan fill="{{ green }}">"blue"</tspan><tspan fill="{{ muted }}">]</tspan></text>
  <text x="126" y="202" font-size="17" fill="{{ muted }}" text-anchor="end">5</text>
  <text x="126" y="234" font-size="17" fill="{{ muted }}" text-anchor="end">6</text>
  <text x="146.0" y="234" font-size="19"><tspan fill="{{ cyan }}">@dataclass</tspan></text>
  <text x="126" y="266" font-size="17" fill="{{ muted }}" text-anchor="end">7</text>
  <text x="146.0" y="266" font-size="19"><tspan fill="{{ magenta }}">class</tspan><tspan fill="{{ yellow }}"> Desk</tspan><tspan fill="{{ foreground }}">:</tspan></text>
  <text x="126" y="298" font-size="17" fill="{{ muted }}" text-anchor="end">8</text>
  <text x="191.6" y="298" font-size="19"><tspan fill="{{ red }}">owner</tspan><tspan fill="{{ foreground }}">: </tspan><tspan fill="{{ cyan }}">str</tspan></text>
  <text x="126" y="330" font-size="17" fill="{{ muted }}" text-anchor="end">9</text>
  <text x="191.6" y="330" font-size="19"><tspan fill="{{ red }}">windows</tspan><tspan fill="{{ foreground }}">: </tspan><tspan fill="{{ cyan }}">list</tspan></text>
  <text x="126" y="362" font-size="17" fill="{{ muted }}" text-anchor="end">10</text>
  <text x="191.6" y="362" font-size="19"><tspan fill="{{ red }}">rounded</tspan><tspan fill="{{ foreground }}">: </tspan><tspan fill="{{ cyan }}">bool</tspan><tspan fill="{{ foreground }}"> = </tspan><tspan fill="{{ orange }}">False</tspan></text>
  <text x="126" y="394" font-size="17" fill="{{ muted }}" text-anchor="end">11</text>
  <text x="126" y="426" font-size="17" fill="{{ accent }}" text-anchor="end" font-weight="700">12</text>
  <text x="191.6" y="426" font-size="19"><tspan fill="{{ magenta }}">def</tspan><tspan fill="{{ blue }}"> open</tspan><tspan fill="{{ muted }}">(</tspan><tspan fill="{{ red }}">self</tspan><tspan fill="{{ foreground }}">, name</tspan><tspan fill="{{ muted }}">)</tspan><tspan fill="{{ foreground }}">:</tspan></text>
  <text x="126" y="458" font-size="17" fill="{{ muted }}" text-anchor="end">13</text>
  <text x="237.2" y="458" font-size="19"><tspan fill="{{ magenta }}">if</tspan><tspan fill="{{ foreground }}"> name </tspan><tspan fill="{{ magenta }}">in</tspan><tspan fill="{{ red }}"> self</tspan><tspan fill="{{ foreground }}">.windows:</tspan></text>
  <text x="126" y="490" font-size="17" fill="{{ muted }}" text-anchor="end">14</text>
  <text x="282.8" y="490" font-size="19"><tspan fill="{{ magenta }}">return</tspan><tspan fill="{{ green }}"> f"</tspan><tspan fill="{{ orange }}">{name}</tspan><tspan fill="{{ green }}"> is already open"</tspan></text>
  <text x="126" y="522" font-size="17" fill="{{ muted }}" text-anchor="end">15</text>
  <text x="237.2" y="522" font-size="19"><tspan fill="{{ red }}">self</tspan><tspan fill="{{ foreground }}">.windows.</tspan><tspan fill="{{ blue }}">append</tspan><tspan fill="{{ muted }}">(</tspan><tspan fill="{{ foreground }}">name</tspan><tspan fill="{{ muted }}">)</tspan></text>
  <text x="126" y="554" font-size="17" fill="{{ muted }}" text-anchor="end">16</text>
  <text x="237.2" y="554" font-size="19"><tspan fill="{{ magenta }}">return</tspan><tspan fill="{{ cyan }}"> len</tspan><tspan fill="{{ muted }}">(</tspan><tspan fill="{{ red }}">self</tspan><tspan fill="{{ foreground }}">.windows</tspan><tspan fill="{{ muted }}">)</tspan><tspan fill="{{ cyan }}"> % </tspan><tspan fill="{{ orange }}">5</tspan></text>
  <text x="126" y="586" font-size="17" fill="{{ muted }}" text-anchor="end">17</text>
  <text x="126" y="618" font-size="17" fill="{{ muted }}" text-anchor="end">18</text>
  <text x="146.0" y="618" font-size="19"><tspan fill="{{ foreground }}">desk = </tspan><tspan fill="{{ yellow }}">Desk</tspan><tspan fill="{{ muted }}">(</tspan><tspan fill="{{ green }}">"you"</tspan><tspan fill="{{ foreground }}">, [], </tspan><tspan fill="{{ orange }}">True</tspan><tspan fill="{{ muted }}">)</tspan></text>
  <text x="126" y="650" font-size="17" fill="{{ muted }}" text-anchor="end">19</text>
  <text x="146.0" y="650" font-size="19"><tspan fill="{{ foreground }}">desk.</tspan><tspan fill="{{ blue }}">open</tspan><tspan fill="{{ muted }}">(</tspan><tspan fill="{{ green }}">"Files"</tspan><tspan fill="{{ muted }}">)</tspan></text>
  <rect x="431.0" y="408" width="11" height="24" fill="{{ cursor }}"/>
  <rect x="73" y="671" width="658" height="32" fill="{{ lighter_background }}"/>
  <path d="M73 671H159L171 687L159 703H73Z" fill="{{ accent }}"/>
  <text x="119.0" y="692" font-size="14" fill="{{ background }}" text-anchor="middle" font-weight="700">NORMAL</text>
  <text x="188" y="692" font-size="16" fill="{{ yellow }}">&#xe606;</text>
  <text x="212" y="692" font-size="14" fill="{{ foreground }}">desk.py</text>
  <text x="298" y="692" font-size="14" fill="{{ green }}">&#xf0418; 3</text>
  <text x="542" y="692" font-size="14" fill="{{ foreground }}" text-anchor="middle">63%   12:25</text>
  <path d="M641 671H731V703H641L629 687Z" fill="{{ accent }}"/>
  <text x="686.0" y="692" font-size="14" fill="{{ background }}" text-anchor="middle" font-weight="700">&#xf0954; 14:40</text>
  <!-- Files -->
  <rect x="742" y="42" width="466" height="350" fill="{{ background }}" stroke="{{ inactive_border }}" stroke-width="3"/>
  <text x="764" y="74" font-size="16" fill="{{ foreground }}" fill-opacity="0.6">~</text>
  <text x="780" y="74" font-size="16" fill="{{ muted }}">/</text>
  <text x="794" y="74" font-size="16" fill="{{ foreground }}" font-weight="700">Projects</text>
  <text x="1150" y="75" font-size="18" fill="{{ muted }}" text-anchor="middle">&#xf0141;</text>
  <text x="1180" y="75" font-size="18" fill="{{ foreground }}" text-anchor="middle">&#xf0142;</text>
  <path d="M743 94H1207M900 94V391" stroke="{{ muted }}" stroke-opacity="0.45"/>
  <text x="764" y="122" font-size="12" fill="{{ accent }}" letter-spacing="2">HOME</text>
  <text x="764" y="155" font-size="17" fill="{{ foreground }}" fill-opacity="0.6">&#xf0219;</text>
  <text x="790" y="155" font-size="15" fill="{{ foreground }}">Documents</text>
  <text x="764" y="194" font-size="17" fill="{{ foreground }}" fill-opacity="0.6">&#xf01da;</text>
  <text x="790" y="194" font-size="15" fill="{{ foreground }}">Downloads</text>
  <text x="764" y="233" font-size="17" fill="{{ foreground }}" fill-opacity="0.6">&#xf075a;</text>
  <text x="790" y="233" font-size="15" fill="{{ foreground }}">Music</text>
  <text x="764" y="272" font-size="17" fill="{{ foreground }}" fill-opacity="0.6">&#xf02e9;</text>
  <text x="790" y="272" font-size="15" fill="{{ foreground }}">Pictures</text>
  <text x="764" y="311" font-size="17" fill="{{ foreground }}" fill-opacity="0.6">&#xf0567;</text>
  <text x="790" y="311" font-size="15" fill="{{ foreground }}">Videos</text>
  <text x="926" y="132" font-size="18" fill="{{ blue }}">&#xf024b;</text>
  <text x="954" y="132" font-size="16" fill="{{ foreground }}">apps</text>
  <text x="1184" y="131" font-size="13" fill="{{ foreground }}" text-anchor="end" fill-opacity="0.6">48</text>
  <rect x="908" y="147" width="292" height="35" fill="{{ selection }}"/>
  <rect x="908" y="147" width="3" height="35" fill="{{ accent }}"/>
  <text x="926" y="171" font-size="18" fill="{{ blue }}">&#xf024b;</text>
  <text x="954" y="171" font-size="16" fill="{{ accent }}">desk</text>
  <text x="1184" y="170" font-size="13" fill="{{ foreground }}" text-anchor="end" fill-opacity="0.6">6</text>
  <text x="926" y="210" font-size="18" fill="{{ magenta }}">&#xf024b;</text>
  <text x="954" y="210" font-size="16" fill="{{ foreground }}">themes</text>
  <text x="1184" y="209" font-size="13" fill="{{ foreground }}" text-anchor="end" fill-opacity="0.6">50</text>
  <text x="926" y="249" font-size="18" fill="{{ green }}">&#xf021f;</text>
  <text x="954" y="249" font-size="16" fill="{{ foreground }}">sunset.png</text>
  <text x="1184" y="248" font-size="13" fill="{{ foreground }}" text-anchor="end" fill-opacity="0.6">4.2 MB</text>
  <text x="926" y="288" font-size="18" fill="{{ yellow }}">&#xf0214;</text>
  <text x="954" y="288" font-size="16" fill="{{ foreground }}">build.sh</text>
  <text x="1184" y="287" font-size="13" fill="{{ foreground }}" text-anchor="end" fill-opacity="0.6">2 KB</text>
  <text x="926" y="327" font-size="18" fill="{{ foreground }}">&#xf0219;</text>
  <text x="954" y="327" font-size="16" fill="{{ foreground }}">notes.md</text>
  <text x="1184" y="326" font-size="13" fill="{{ foreground }}" text-anchor="end" fill-opacity="0.6">9 KB</text>
  <text x="926" y="366" font-size="18" fill="{{ red }}">&#xf05c4;</text>
  <text x="954" y="366" font-size="16" fill="{{ foreground }}">photos.zip</text>
  <text x="1184" y="365" font-size="13" fill="{{ foreground }}" text-anchor="end" fill-opacity="0.6">81 MB</text>
  <!-- Music -->
  <rect x="742" y="402" width="466" height="302" fill="{{ background }}" stroke="{{ inactive_border }}" stroke-width="3"/>
  <rect x="764" y="424" width="52" height="52" fill="{{ accent }}"/>
  <text x="790" y="460" font-size="30" fill="{{ background }}" text-anchor="middle">&#xf075a;</text>
  <text x="832" y="446" font-size="17" fill="{{ foreground }}" font-weight="700">Organised Chaos</text>
  <text x="832" y="468" font-size="14" fill="{{ foreground }}" fill-opacity="0.6">Reynard Linux</text>
  <text x="1112" y="459" font-size="23" fill="{{ foreground }}" text-anchor="middle">&#xf04ae;</text>
  <text x="1148" y="459" font-size="23" fill="{{ accent }}" text-anchor="middle">&#xf03e4;</text>
  <text x="1184" y="459" font-size="23" fill="{{ foreground }}" text-anchor="middle">&#xf04ad;</text>
  <rect x="764.0" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="764.0" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="764.0" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="764.0" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="780.4" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="780.4" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="780.4" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="780.4" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="780.4" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="780.4" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="796.7" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="796.7" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="796.7" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="796.7" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="796.7" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="813.1" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="813.1" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="813.1" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="813.1" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="813.1" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="813.1" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="813.1" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="813.1" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="829.4" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="829.4" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="829.4" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="829.4" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="829.4" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="829.4" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="829.4" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="829.4" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="829.4" y="573.2" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="829.4" y="563.6" width="13" height="7" fill="{{ orange }}"/>
  <rect x="829.4" y="554.0" width="13" height="7" fill="{{ orange }}"/>
  <rect x="845.8" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="845.8" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="845.8" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="845.8" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="845.8" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="845.8" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="845.8" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="845.8" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="845.8" y="573.2" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="862.2" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="862.2" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="862.2" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="862.2" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="862.2" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="862.2" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="862.2" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="878.5" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="878.5" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="878.5" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="878.5" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="878.5" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="878.5" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="878.5" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="878.5" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="894.9" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="894.9" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="894.9" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="894.9" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="894.9" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="894.9" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="894.9" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="894.9" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="894.9" y="573.2" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="894.9" y="563.6" width="13" height="7" fill="{{ orange }}"/>
  <rect x="894.9" y="554.0" width="13" height="7" fill="{{ orange }}"/>
  <rect x="894.9" y="544.4" width="13" height="7" fill="{{ orange }}"/>
  <rect x="911.2" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="911.2" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="911.2" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="911.2" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="911.2" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="911.2" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="911.2" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="911.2" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="911.2" y="573.2" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="911.2" y="563.6" width="13" height="7" fill="{{ orange }}"/>
  <rect x="911.2" y="554.0" width="13" height="7" fill="{{ orange }}"/>
  <rect x="911.2" y="544.4" width="13" height="7" fill="{{ orange }}"/>
  <rect x="911.2" y="534.8" width="13" height="7" fill="{{ red }}"/>
  <rect x="911.2" y="525.2" width="13" height="7" fill="{{ red }}"/>
  <rect x="927.6" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="927.6" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="927.6" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="927.6" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="927.6" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="927.6" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="927.6" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="927.6" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="927.6" y="573.2" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="927.6" y="563.6" width="13" height="7" fill="{{ orange }}"/>
  <rect x="927.6" y="554.0" width="13" height="7" fill="{{ orange }}"/>
  <rect x="944.0" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="944.0" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="944.0" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="944.0" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="944.0" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="944.0" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="944.0" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="944.0" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="944.0" y="573.2" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="960.3" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="960.3" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="960.3" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="960.3" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="960.3" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="960.3" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="960.3" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="976.7" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="976.7" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="976.7" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="976.7" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="976.7" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="976.7" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="993.0" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="993.0" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="993.0" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="993.0" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="993.0" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="993.0" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="993.0" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="993.0" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="993.0" y="573.2" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1009.4" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1009.4" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="1009.4" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="1009.4" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="1009.4" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="1009.4" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1009.4" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1009.4" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1009.4" y="573.2" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1009.4" y="563.6" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1009.4" y="554.0" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1009.4" y="544.4" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1025.8" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1025.8" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="1025.8" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="1025.8" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="1025.8" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="1025.8" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1025.8" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1025.8" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1025.8" y="573.2" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1025.8" y="563.6" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1025.8" y="554.0" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1025.8" y="544.4" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1025.8" y="534.8" width="13" height="7" fill="{{ red }}"/>
  <rect x="1025.8" y="525.2" width="13" height="7" fill="{{ red }}"/>
  <rect x="1025.8" y="515.6" width="13" height="7" fill="{{ red }}"/>
  <rect x="1042.1" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1042.1" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="1042.1" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="1042.1" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="1042.1" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="1042.1" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1042.1" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1042.1" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1042.1" y="573.2" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1042.1" y="563.6" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1042.1" y="554.0" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1042.1" y="544.4" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1042.1" y="534.8" width="13" height="7" fill="{{ red }}"/>
  <rect x="1058.5" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1058.5" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="1058.5" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="1058.5" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="1058.5" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="1058.5" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1058.5" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1058.5" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1058.5" y="573.2" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1058.5" y="563.6" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1074.8" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1074.8" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="1074.8" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="1074.8" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="1074.8" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="1074.8" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1074.8" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1074.8" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1091.2" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1091.2" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="1091.2" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="1091.2" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="1091.2" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="1091.2" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1091.2" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1091.2" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1091.2" y="573.2" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1091.2" y="563.6" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1091.2" y="554.0" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1107.6" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1107.6" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="1107.6" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="1107.6" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="1107.6" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="1107.6" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1107.6" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1107.6" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1107.6" y="573.2" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1107.6" y="563.6" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1107.6" y="554.0" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1107.6" y="544.4" width="13" height="7" fill="{{ orange }}"/>
  <rect x="1107.6" y="534.8" width="13" height="7" fill="{{ red }}"/>
  <rect x="1123.9" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1123.9" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="1123.9" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="1123.9" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="1123.9" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="1123.9" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1123.9" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1123.9" y="582.8" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1123.9" y="573.2" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1140.3" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1140.3" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="1140.3" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="1140.3" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="1140.3" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="1140.3" y="602.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1140.3" y="592.4" width="13" height="7" fill="{{ yellow }}"/>
  <rect x="1156.6" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1156.6" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="1156.6" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="1156.6" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <rect x="1156.6" y="611.6" width="13" height="7" fill="{{ green }}"/>
  <rect x="1173.0" y="650.0" width="13" height="7" fill="{{ green }}"/>
  <rect x="1173.0" y="640.4" width="13" height="7" fill="{{ green }}"/>
  <rect x="1173.0" y="630.8" width="13" height="7" fill="{{ green }}"/>
  <rect x="1173.0" y="621.2" width="13" height="7" fill="{{ green }}"/>
  <text x="764" y="690" font-size="12" fill="{{ foreground }}" fill-opacity="0.6">1:52</text>
  <text x="1186" y="690" font-size="12" fill="{{ foreground }}" text-anchor="end" fill-opacity="0.6">3:40</text>
  <rect x="806" y="684" width="338" height="4" fill="{{ muted }}"/>
  <rect x="806" y="684" width="172" height="4" fill="{{ accent }}"/>
  <circle cx="978" cy="686" r="6" fill="{{ accent }}"/>
</svg>
