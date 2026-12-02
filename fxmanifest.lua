fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'prae_troll'
author 'แพร'
description 'แพร Troll Management - High Performance FiveM Admin Troll System'
version '1.0.0'

shared_scripts {
    '@es_extended/imports.lua',
    'config.lua'
}

client_scripts {
    'client/main.lua'
}

server_scripts {
    'server/main.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js'
}
