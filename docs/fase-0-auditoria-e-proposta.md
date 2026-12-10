# Biblioteca de Ideias: Fase 0 (auditoria e proposta)

10/12/2026 · versão 0.5.0 · commit `4b73ddd` · nada foi implementado nesta fase.

## 1. Diagnóstico do estado atual

**Arquitetura.** Aplicativo desktop em Python + Qt/QML (Kirigami), em `src/`.

| Parte | Arquivo | Papel |
|---|---|---|
| Dados | `storage.py` | Markdown, validação, gravação atômica, nomes |
| Sincronização | `git_sync.py` | fila única de Git, destino fixo e privado |
| Conflitos | `conflicts.py` | comparação por UUID e escolha manual |
| Instalação | `bootstrap.py` | login GitHub e clone validado do cofre |
| Ponte | `backend.py` | liga o domínio à tela |
| Tela | `qml/Main.qml` (506 linhas) | quadro e todos os diálogos num arquivo só |

**Dados.** Não há banco de dados. O cofre é um repositório Git privado, separado do código. Cada ideia é um `.md` com quatro campos no cabeçalho (`id`, `titulo`, `criada_em`, `atualizada_em`). O quadro é a pasta (`entrada`, `avaliando`, `planejada`, `em-andamento`, `arquivada`), fixa no código. O nome do arquivo vem do título.

**Testes.** 104 de 104 passam. Cobrem armazenamento, Git, conflitos, instalação e edições externas. Não há teste da tela.

**Cofre real:** abriu e sincronizou em 10/12/2026.

### Limitações que importam para a evolução

1. **Campos extras do cabeçalho são apagados ao salvar.** Testado: um campo `empresa:` escrito à mão some no primeiro "Salvar". Como editar direto na pasta agora é suportado, isso já é perda de dados possível.
2. **Só as cinco colunas aceitam Markdown.** Um `.md` em qualquer outra pasta faz a resolução de conflitos falhar (`conflicts.py`, `_snapshot`).
3. **Arquivo auxiliar que muda trava a reconciliação.** Metadados em JSON ou YAML à parte seriam um problema.
4. **UUID duplicado bloqueia o quadro inteiro** (por exemplo, copiar um cartão no gerenciador de arquivos).
5. Colunas, repositório do cofre e conta GitHub estão fixos no código.
6. Cada atualização relê todos os arquivos. Suficiente para centenas; revisar só quando houver lentidão medida.

## 2. As melhorias: o que existe

| # | Melhoria | Situação | Evidência |
|---|---|---|---|
| 1 | Prévia ao lado do editor | **Parcial** | prévia existe como aba separada |
| 2 | Atalhos de título, checklist, negrito | **Parcial** | há botões; nenhum atalho de teclado |
| 3 | Continuação de listas | **Ausente** | sem tratamento de Enter |
| 4 | Imagens e mapa mental | **Ausente** | a prévia remove imagens |
| 5 | Ajuda de IA ou copiar com pré-prompt | **Ausente** | |
| 6 | Renomear quadros | **Ausente** | colunas fixas no código |
| 7 | Arrastar cartões | **Ausente** | mover só pela caixa "Coluna" no editor |
| 8 | Nova ideia em cada quadro | **Ausente** | um botão só; sempre cria em Entrada |
| 9 | Mostrar versão | **Ausente** | 0.5.0 definida, não exibida |
| 10 | Outros sistemas operacionais | **Ausente** | KDE, caminhos Linux, `renameat2` |
| 11 | Fonte local para o Codex | **Parcial** | Markdown legível; sem contrato definido |

Objetivos extras: título e nome sincronizados (**concluído**, testado); botão Sincronizar (**concluído**, cofre real sincronizado); login em outra instalação (**implementado, não verificado** em segunda máquina real); conflitos visíveis (**implementado, testado só em ambiente de teste**); recuperar versões (**parcial**: histórico Git, sem tela).

Observação da tela atual (captura com dados fictícios): cinco colunas fixas ocupam a janela inteira mesmo vazias, não há busca nem filtro, os textos secundários têm contraste baixo e a barra tem cinco botões de mesmo peso.

## 3. Arquitetura proposta

### Onde eu discordo da especificação

- **Diretorias e equipes não devem ser níveis da árvore.** Uma tarefa costuma envolver mais de uma diretoria, e empresas pequenas podem não ter nenhuma. A árvore fica **Holding → Empresa → Projeto → Tarefa**. Diretoria é um registro ligado à empresa ou ao projeto e um **filtro** nas tarefas. "Equipe" espera até existirem agentes.
- **Ideia não é tarefa nem projeto.** As cinco colunas atuais são o funil de uma ideia. Elas continuam como estão, numa área **Ideias**. Uma ideia pode ser ligada a uma empresa e **promovida** a projeto, guardando o vínculo. Nenhum cartão atual é convertido sozinho.
- **Sem banco de dados e sem índice versionado.** O índice central é montado em memória a partir dos arquivos. Um índice gravado no Git geraria conflitos. SQLite como cache só se a lentidão for medida.
- **Holding única e implícita:** é o próprio cofre.
- **Sem agentes, eventos ou orquestrador agora.** UUIDs e vínculos já permitem adicioná-los depois.

### Camadas

- `storage` passa a trabalhar com **tipos** (ideia, empresa, projeto, tarefa) descritos num único lugar, usado também por Git, conflitos e instalação.
- Um índice em memória resolve vínculos e contagens.
- `Main.qml` é dividido em navegação, páginas, quadro, editor e diálogos.
- Git continua igual.

## 4. Layout e navegação

Duas regiões fixas (lateral e conteúdo). O painel de detalhes abre à direita só quando há um item selecionado.

```
┌───────────────────┬──────────────────────────────────────────────┬──────────────┐
│ Buscar…           │ Holding › Empresa A › Site novo   [Sincroniz.]│ Tarefa       │
│                   │                                              │              │
│ ⌂ Visão geral     │ Site novo                         Em operação│ Estado       │
│ ✦ Ideias      (7) │ Objetivo: …                                  │ Diretoria    │
│                   │                                              │ Prazo        │
│ EMPRESAS       +  │ Resumo │ Quadro │ Lista │ Documentos │ Decisões│ Depende de   │
│ ▾ Empresa A       │ ──────────────────────────────────────────── │              │
│    ▸ Site novo    │ A fazer     Em andamento  Em revisão  Feito  │ Descrição    │
│    ▸ Aplicativo   │ ┌────────┐  ┌────────┐               ┌─────┐ │ (Markdown)   │
│ ▸ Empresa B       │ │ Tarefa │  │ Tarefa │               │ ... │ │              │
│                   │ └────────┘  └⚠ bloq.─┘               └─────┘ │              │
│ ⚙ Configurações   │ + tarefa    + tarefa      + tarefa           │              │
└───────────────────┴──────────────────────────────────────────────┴──────────────┘
```

| Tela | Mostra |
|---|---|
| Visão geral | cartões das empresas, o que está em andamento e bloqueado, ideias novas |
| Empresa | o que é, problema, objetivo, estado, projetos, diretorias, decisões; quadro agregado |
| Projeto | objetivo, critérios de aceite, quadro, lista, documentos, decisões |
| Ideias | o quadro atual, sem mudança de comportamento |

- O caminho no topo sempre diz onde você está.
- Indicadores são só **contagens de dados reais**. Nada de percentual inventado.
- Em tela estreita, a lateral recolhe e o painel vira página.
- Arrastar cartões, com alternativa por menu e teclado. "Bloqueada" é um selo, não uma coluna.

## 5. Modelo de dados

```
cofre/
  entrada/ avaliando/ planejada/ em-andamento/ arquivada/   ← ideias, intocadas
  empresas/<titulo>.md
  projetos/<titulo>.md
  tarefas/<titulo>--<6 do id>.md
  diretorias/ documentos/ decisoes/                         ← quando chegar a vez
```

Pastas **planas** e vínculos por UUID: mover um projeto de empresa muda um campo, não move arquivos.

```yaml
---
id: 3f2c…            # nunca muda
titulo: Publicar o site
criada_em: 2026-12-10T16:00:00-03:00
atualizada_em: 2026-12-10T16:00:00-03:00
projeto: 9a1b…       # a empresa vem do projeto, sem repetir
estado: a-fazer      # a-fazer | em-andamento | em-revisao | concluida
bloqueada_por: []    # UUIDs
diretoria: null
---
## Descrição

## Critérios de aceite
- [ ]
```

| Tipo | Campos próprios |
|---|---|
| Empresa | `estado`; no texto: o que é, problema, público, modelo, objetivos |
| Projeto | `empresa`, `estado`, `ideia_origem` |
| Tarefa | `projeto`, `estado`, `bloqueada_por`, `diretoria`, `prazo` |
| Ideia | os quatro atuais, mais `empresa` opcional |

Tarefas levam sufixo no nome porque títulos como "Definir logo" vão se repetir entre projetos. Subtarefas são checklists no próprio Markdown.

## 6. Riscos de compatibilidade e preservação

| Risco | Como evitar |
|---|---|
| Salvar apaga campos novos | preservar campos desconhecidos **antes** de criar qualquer campo |
| Pastas novas quebram conflitos | ensinar os tipos a Git, conflitos e instalação antes de criar a primeira empresa |
| Instalação antiga em outro computador apaga campos ou trava | versão de formato no cofre; atualizar todas as instalações antes de usar os novos tipos |
| Promoção de ideia interrompida no meio | operação com diário, como o salvamento atual |
| Migração dá errado | não há migração: as pastas atuais não mudam. Tudo é acréscimo e reversível pelo Git |

Antes do incremento 2: cópia completa do cofre e ensaio numa cópia.

## 7. Roadmap

| # | Etapa | Pronto quando |
|---|---|---|
| 1 | **Fundação do cofre** | campos extras sobrevivem a salvar e a conflito; um tipo novo em pasta nova sincroniza e reconcilia nos testes; cofre atual abre sem nenhuma alteração |
| 2 | Lateral, Visão geral e Empresas | criar, editar e abrir empresa; ligar ideia a empresa; Ideias igual a antes |
| 3 | Projetos e promover ideia | promover mantém a ideia e o vínculo; interrupção não deixa meio-estado |
| 4 | Tarefas e quadro contextual | mesmas tarefas no quadro do projeto e da empresa; arrastar e teclado |
| 5 | Uso diário | atalhos, Enter em listas, prévia lado a lado, nova ideia por coluna, versão visível |
| 6 | Diretorias, decisões, documentos | filtro por diretoria; páginas ligadas ao contexto |
| depois | Eventos e agentes | só com necessidade comprovada no uso |

A etapa 5 é barata e independente; pode ser intercalada se o editor incomodar no dia a dia.

**Plano de testes (todas as etapas):** testes automáticos com cofres temporários; cada tipo passa por criar, editar, renomear, editar por fora, sincronizar e conflitar; ensaio numa cópia do cofre antes do real; conferência da tela por captura com dados fictícios.

## 8. Primeiro incremento recomendado

**Etapa 1, Fundação do cofre.** Não muda a tela, mas sem ela os dados de uma empresa podem ser apagados ou travar a sincronização.

- **Escopo:** preservar campos desconhecidos; registrar os tipos num lugar só; versão de formato; testes.
- **Arquivos:** `storage.py`, `conflicts.py`, `git_sync.py`, `bootstrap.py`, `tests/`.
- **Risco principal:** mexer em conflitos. Mitigação: manter os testes atuais passando sem alterá-los.
- **Fora:** telas, empresas, tarefas.

A etapa 2 vem logo em seguida e já entrega a mudança visível.

## Decisões que preciso de você

1. Diretorias como filtro, e não como nível da árvore (recomendado)?
2. Ideias numa área própria, promovidas a projeto (recomendado)?
3. Só Linux/KDE por enquanto (recomendado; outros sistemas depois, sem trocar o formato dos dados)?
