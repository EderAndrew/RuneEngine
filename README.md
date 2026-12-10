# Rune Engine — protótipo 0.1

Godot 4.x, GDScript, com o atlas de runas fornecido. Importe project.godot no Project Manager e pressione F6 na cena main.tscn ou F5 para executar o projeto.

- Clique numa runa do inventário e depois no tabuleiro para posicionar/substituir. Botão direito remove e devolve a peça.
- Space ou START inicia a onda. O circuito inicial já funciona.
- O núcleo fornece energia; o fluxo segue para a direita preferencialmente, depois para cima e para baixo, sem revisitar peças. O gerador seleciona uma saída. Cada Split divide o dano por `n^0,15`, com `n` igual ao número de saídas operacionais selecionadas. Linhas cinza representam adjacência, não necessariamente fluxo ativo.
- Fire: queimadura; Ice: lentidão; Shock: dano em cadeia; Boost: amplifica dano (fator original 2); Speed: reduz intervalo; Charge: aumenta dano e intervalo; Echo: amplifica dano (fator original 1,6); Emitter: dispara; Wire: conexão; Split: ramifica com redução de dano.
- Após cada onda escolha uma recompensa. Sobreviva a 10 ondas. R reinicia após vitória/derrota.
- Três inimigos: normal, rápido e resistente. Interface em inglês provisória. Sem chefe, fusões elementais ou progressão permanente.

## Métricas de combate

A cena guarda o histórico por onda em memória até reiniciar a partida. O relatório na arena continua exibindo dano efetivo e abates por célula emissora.

- **Duração.** Segundos simulados em combate, incluindo o passo que termina a onda.
- **Previstos por tipo.** Inimigos programados quando a onda começa. A contagem usa uma cópia do estado aleatório e pode incluir inimigos que nunca nasceram se houver derrota. Tipos 0, 1 e 2 correspondem a comum, corredor e tanque.
- **Eliminados e chegadas.** Contados ao remover cada inimigo, em categorias mutuamente exclusivas. O emissor recebe um abate somente no evento que cruza de vida positiva para zero ou menos.
- **Disparos.** Uma contagem por ataque primário realizado. Saltos e pulsos de queimadura entram no dano, sem contar como disparos.
- **Dano nominal, efetivo e excedente.** O nominal é o dano calculado em cada aplicação após os modificadores existentes. O efetivo é limitado à vida positiva antes da aplicação. O excedente é a diferença, incluindo tentativas em alvos já mortos no quadro. O efetivo é dividido em impacto direto, queimadura e cadeia, com atribuição à célula de origem. Um acerto útil em cadeia é um salto que causou dano efetivo positivo.
- **Menor distância à defesa.** Distância horizontal após o movimento, amostrada apenas para inimigos vivos e limitada a zero ao alcançar ou ultrapassar a linha. Sem amostras, o valor permanece infinito.

Para repetir as comparações em modo sem janela, execute na pasta do projeto:

    godot --headless --path . --script res://tests/combat_comparison.gd

### Validação topológica

O combate fica bloqueado enquanto houver um anel de adjacências ortogonais ligado ao gerador. A validação considera a ligação física, inclusive em trechos que o fluxo não percorre. Peças isoladas, diagonais e anéis desconectados não afetam a validação. O tabuleiro continua editável durante a preparação.

A prioridade direita, cima e baixo permanece nas runas comuns, mesmo se a primeira saída terminar sem emissor. Na mesma ordem, o gerador seleciona o primeiro caminho operacional e o Split seleciona até dois. Apenas caminhos que chegam a um emissor podem ser selecionados. Ramos descartados ficam fora dos ataques, do consumo e da divisão de dano. A detecção de anéis considera todo o componente físico conectado ao gerador, inclusive os ramos descartados.

### Contabilidade de energia por ramo

A cena guarda o cálculo em `circuit_energy`, separado dos atributos e da resolução de combate. Cada registro cobre um trecho exclusivo do seu ponto de entrada até o emissor ou o próximo Split, incluindo o custo de 2 mana/s desse Split. O trecho inicial inclui os custos compartilhados uma única vez. A energia disponível é a cota na entrada, e o excedente e o déficit são as diferenças positivas entre essa cota e o custo nominal.

O excedente de um trecho com Split vira a cota dos filhos. Com duas saídas operacionais, cada uma recebe metade. Com uma saída, ela recebe todo o saldo. Splits encadeados repetem a operação dentro da própria cota. O excedente de um ramo terminal fica nesse ramo, mesmo se outro tiver déficit. Para somar o saldo final, conte apenas o excedente dos ramos terminais, pois os demais saldos já foram repassados.

A contabilidade usa as saídas selecionadas pelo compilador. Conforme o GDD v1.6, cada Echo operacional custa provisoriamente 3 mana/s e tem fator original 1,6. O bônus efetivo segue a regra de amplificação da v1.9, e um Echo antes de um Split beneficia os emissores descendentes. A eficiência individual segue o GDD v1.7. Cada emissor usa a razão entre a cota e o custo do trecho terminal, limitada a 0–100%. O fator ajusta o impacto e os ticks de Fire. Shock deriva do impacto ajustado, e Ice mantém a lentidão quando tem energia positiva. Com 0%, o emissor fica inativo. A preparação informa emissores reduzidos ou inativos, inclusive quando o déficit é local.

### Riscos de balanceamento

O dano cresce exponencialmente ao repetir amplificadores multiplicativos, enquanto o consumo cresce linearmente. Amplificadores antes de uma divisão beneficiam vários emissores com um único custo compartilhado. Ice aplica lentidão integral mesmo com eficiência positiva baixa.

### Amplificação provisória (GDD v1.9)

Boost (2), Echo (1,6) e Charge (2,5) compartilham um contador por caminho operacional. Cada amplificador aplica `1 + (fator - 1) × 0,80^k` ao dano e incrementa `k`, que começa em zero. Splits repassam o estado acumulado para cada ramo, e cada ramo avança seu próprio contador. As demais runas não contam. O dano compilado ainda recebe a divisão do Split e a eficiência terminal conforme as regras vigentes.

O valor 0,85 permanece como alternativa de balanceamento futuro. A ordem que põe os maiores bônus primeiro tende a maximizar o impacto em linha. A posição antes de um Split também afeta custos e cadência compartilhados. A viabilidade das builds ramificadas continua em avaliação.

### Divisão nominal por Split (GDD v2.1)

Cada Split aplica `D / n^0,15` ao dano acumulado. Com uma saída, o dano é preservado. Em Splits encadeados, cada divisão atua sobre o dano já dividido. Ramos descartados ficam fora de `n`. Um caminho selecionado com emissor a 0% ainda conta para a divisão, embora o emissor não dispare. A eficiência terminal atua uma única vez no combate.

O expoente 0,10 é uma alternativa futura de balanceamento. Em uma árvore binária completa com `h` níveis, sem novos amplificadores e com eficiência integral, o impacto agregado teórico é `D × 2^[h(1 − 0,15)]`. Com quatro terminais e dano inicial de 20, a soma dos impactos é 64,98. Isso favorece amplificadores antes de vários Splits. Cotas locais, cadência e seleção de alvos limitam quanto desse potencial vira dano efetivo. A viabilidade das configurações ramificadas segue em avaliação.
