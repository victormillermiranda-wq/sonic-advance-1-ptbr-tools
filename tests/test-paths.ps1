$p = 'C:\Pasta com espaço\TRADUÇÃO\arquivo.txt'
if ($p -notmatch 'TRADUÇÃO') { throw 'Falha UTF-8.' }
