# Vzhled DMG pro dmgbuild: MLAB vlevo, slozka Aplikace vpravo, sipka mezi nimi.
import os.path

app = defines.get('app')  # noqa: F821 (dodava dmgbuild)
name = os.path.basename(app)

format = 'UDZO'
filesystem = 'HFS+'
files = [app]
symlinks = {'Applications': '/Applications'}
icon = os.path.join(app, 'Contents/Resources/AppIcon.icns')
background = 'ci/dmg/background.png'
window_rect = ((200, 160), (640, 400))
default_view = 'icon-view'
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
icon_size = 120
text_size = 13
icon_locations = {name: (165, 190), 'Applications': (475, 190)}
