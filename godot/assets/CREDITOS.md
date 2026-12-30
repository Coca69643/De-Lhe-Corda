# Créditos — assets desta pasta

## Abertura tipográfica (splash)

- `splash.png` e `splash_texto.png` — a marca "Duck Dream Studio" composta
  por **tipografia DejaVu Serif Bold** (© Bitstream; licença livre —
  Bitstream Vera/Arev license), renderizada na hora por
  `scripts/make_splash.py` (PIL/numpy): ouro facetado em 8 degraus, chanfro
  claro/escuro, halo ambiente sobre fundo #0A0A0C. A pedido do usuário:
  **texto escrito**, fade in e fade out — nada de imagem de logo.
- `splash_icon.png` — o pato dourado do selo do estúdio dentro do círculo
  de 192 dp (máscara do Android 12+), recorte do selo reconstruído
  (`logo.png`). O Android 12+ só mostra um círculo estático; o fade
  acontece na abertura do jogo (`res://scenes/abertura.tscn`).
- `logo.png` / `logo_orig.png` — o selo do estúdio, do anexo do usuário.
  O anexo chegava cortado na linha de baixo do letreiro (o arquivo termina
  na linha 1280 de 1493; a linha "STUDIO" existe só pela metade lá) — por
  isso o letreiro incompleto não aparece nas composições. Preservado aqui
  para a posteridade do estúdio; **não é usado na abertura**.
