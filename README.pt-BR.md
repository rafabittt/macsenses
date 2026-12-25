<p align="center"><img src="docs/assets/icon-256.png" width="128" height="128" alt="Ícone do MacSenses"></p>

<h1 align="center">MacSenses</h1>

<p align="center">Dê batidinhas no MacBook, toque na tela ou deslize o dedo nas bordas do trackpad para disparar atalhos.<br>
App gratuito e de código aberto para a barra de menus dos MacBooks com Apple Silicon.</p>

<p align="center">
  <a href="https://github.com/rafabittt/macsenses/releases/latest/download/MacSenses.dmg"><b>Baixar MacSenses.dmg</b></a> ·
  <a href="https://rafabitt.com.br/macsenses/pt/">Site</a> ·
  <a href="README.md">English</a>
</p>

<p align="center"><img src="docs/assets/screenshot-light.png" width="640" alt="Janela do MacSenses: batidas à esquerda e à direita do trackpad ligadas a atalhos"></p>

O MacSenses lê o sensor de movimento, o sensor de ângulo da tampa e o trackpad que já existem no seu MacBook e transforma gestos pequenos em atalhos:

- **Batidas no corpo.** Uma batidinha no apoio das mãos, à esquerda ou à direita do trackpad: tap, tap tap ou tap tap tap. São 6 atalhos.
- **Toques na tela.** Divida a tela em 4, 6 ou 9 zonas e dê uma ação para cada uma.
- **Bordas do trackpad.** Deslize um dedo na borda esquerda para o brilho e na direita para o volume. Uma borda também pode controlar luz do teclado, faixas da música, mesas (Spaces), zoom ou abas.
- **Aba Sensores.** Mostra cada sensor que o app lê e a leitura ao vivo.

Cada ação pode ser um atalho de teclado, uma tecla de mídia ou abrir um app. Você ensina suas batidas uma vez (calibragem), por exemplo na mesa e no colo.

## Requisitos

- Mac com Apple Silicon. Macs Intel não são compatíveis.
- Para as batidas, um MacBook com o sensor de movimento. [Relatos públicos](https://github.com/olvvier/apple-silicon-accelerometer) de desenvolvedores que leem o mesmo sensor apontam o MacBook Air com M2 ou mais novo e o MacBook Pro com M1 Pro, M1 Max, M2 ou mais novo. O MacBook Air M1 e o MacBook Pro M1 de 13 polegadas (2020), segundo os relatos, não têm, e os Macs de mesa também não. Sem o sensor, o app abre e avisa.
- macOS 14 Sonoma ou mais novo.

## Instalar

1. Baixe o [MacSenses.dmg](https://github.com/rafabittt/macsenses/releases/latest/download/MacSenses.dmg).
2. Abra e arraste o MacSenses para Aplicativos.
3. Abra o MacSenses. Ele fica na barra de menus.

O app é assinado com Developer ID e notarizado. Ele procura atualizações sozinho (Sparkle), e você também pode usar **Procurar atualizações…** no menu dele.

## Permissões

| Permissão | Para quê | Obrigatória |
|---|---|---|
| Acessibilidade | Disparar o atalho e segurar o cursor parado enquanto você desliza na borda | Sim |
| Monitoramento de Entrada | Saber *quando* você digita ou clica, para não confundir com batida. Nunca guarda qual tecla | Não |

O sensor de movimento e o trackpad não pedem permissão.

## Privacidade

Tudo é lido e fica no seu Mac. Sem conta, sem análise de uso, sem telemetria. A única conexão é a procura de atualizações, que baixa a lista de versões deste repositório no GitHub.

## Situação e limites conhecidos

Esta é uma versão inicial (0.1). Leia antes de depender dela:

- **APIs internas.** O macOS não tem API pública para o sensor de movimento, o ângulo da tampa ou os dedos do trackpad. O MacSenses lê esses dados pelo IOKit HID e pelo framework MultitouchSupport. Uma atualização do macOS pode quebrar qualquer um deles; o app continua abrindo e mostra "sem leitura" quando falta um sensor. Também por isso ele não pode estar na Mac App Store.
- **Testado:** batidas no corpo com o Mac na mesa, em um MacBook com Apple Silicon (esquerda e direita reconhecidas em batidas reais gravadas). Leitura dos sensores, do ângulo da tampa e dos dedos do trackpad.
- **Ainda não testado:** batidas com o Mac no colo, toques na tela com o dedo de verdade, deslizes nas bordas com o dedo de verdade (direção, tamanho do passo, cursor parado, clique háptico, teclas de luz do teclado), sono e despertar, e Magic Trackpad externo.

Relatos de problemas são bem-vindos em [Issues](https://github.com/rafabittt/macsenses/issues).

## Compilar

```bash
git clone https://github.com/rafabittt/macsenses.git
cd macsenses
swift test          # testes do núcleo
./build.sh --run    # monta o MacSenses.app (assinatura ad-hoc) e abre
```

## Mais apps grátis

Outros apps de Mac grátis e open source do mesmo autor: [rafabitt.com.br](https://rafabitt.com.br/).

## Licença

[MIT](LICENSE). Feito por [Rafael Bittencourt](https://github.com/rafabittt) · **by rafabittt**.

Se o MacSenses for útil para você, uma ⭐ no GitHub ajuda mais gente a encontrar o app.
