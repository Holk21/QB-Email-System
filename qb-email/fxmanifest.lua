fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'qb-email'
author 'ChatGPT'
description 'In-game Email System for QBCore'
version '1.0.0'

ui_page 'html/index.html'

files {
  'html/index.html',
  'html/styles.css',
  'html/script.js',
  'html/assets/*'
}

client_scripts {
  'client/email.lua'
}

server_scripts {
  '@oxmysql/lib/MySQL.lua',
  'server/email.lua'
}
