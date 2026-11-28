{headline:.title, date:.date, authorName:$author.name, authorURL:$author.website, tagLabels:($tags | map(.label)), draft:.draft, tagCount:($tags | length)}
