import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/profile_provider.dart';
import '../widgets/glass_card.dart';
import '../widgets/profile_avatar.dart';

enum _TutorialLevel { essential, advanced, all }

class _TutorialTopic {
  final String id;
  final String category; // treino | agenda | dieta | progresso | widgets | watch
  final bool isAdvanced;
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final List<String> steps;
  final String tip;

  const _TutorialTopic({
    required this.id,
    required this.category,
    required this.isAdvanced,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.steps,
    required this.tip,
  });
}

class AppTutorialScreen extends StatefulWidget {
  const AppTutorialScreen({super.key});

  @override
  State<AppTutorialScreen> createState() => _AppTutorialScreenState();
}

class _AppTutorialScreenState extends State<AppTutorialScreen> {
  _TutorialLevel _level = _TutorialLevel.essential;
  String _selectedCategory = 'todas';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _expandedIds = {};

  static const List<(String, String)> _categories = [
    ('todas', 'Todas'),
    ('treino', 'Treino'),
    ('agenda', 'Agenda'),
    ('dieta', 'Dieta'),
    ('progresso', 'Progresso'),
    ('widgets', 'Widgets'),
    ('watch', 'Apple Watch'),
  ];

  static const List<({IconData icon, Color color, String title, String desc})> _quickSlides = [
    (
      icon: Icons.play_circle_fill_rounded,
      color: Colors.green,
      title: '1. Comece em 1 toque',
      desc: 'Na tela inicial, toque no treino de hoje ou escolha um treino rápido para começar.',
    ),
    (
      icon: Icons.calendar_month_rounded,
      color: Colors.orange,
      title: '2. Sua agenda, seu ritmo',
      desc: 'Use Semana Fixa (Seg a Dom) ou Lista Contínua (sequência automática sem perder o fio).',
    ),
    (
      icon: Icons.water_drop_rounded,
      color: Colors.lightBlue,
      title: '3. Dieta & Água rápidas',
      desc: 'Repita refeições de ontem em 1 toque e some +250ml de água sem esforço.',
    ),
    (
      icon: Icons.trending_up_rounded,
      color: Colors.purple,
      title: '4. Evolução automática',
      desc: 'O app registra recordes (PRs), sugere subir carga e compara suas medidas.',
    ),
    (
      icon: Icons.watch_rounded,
      color: Colors.teal,
      title: '5. Apple Watch & Widgets',
      desc: 'Treine direto no relógio (mesmo sem celular) e controle o descanso na Tela Bloqueada.',
    ),
  ];

  static const List<_TutorialTopic> _topics = [
    // ================= ESSENCIAIS =================
    _TutorialTopic(
      id: 'treino_basico',
      category: 'treino',
      isAdvanced: false,
      icon: Icons.fitness_center_rounded,
      color: Colors.green,
      title: 'Iniciar e registrar um treino',
      subtitle: 'O básico do dia a dia na academia',
      steps: [
        'Na aba Início, toque no botão principal do card "Treino Planejado para Hoje".',
        'Para cada série, ajuste peso e repetições se precisar e toque no check para concluir.',
        'Ao marcar uma série, o timer de descanso inicia automaticamente.',
        'Quando terminar todos os exercícios, toque em Finalizar para ver o resumo e salvar.',
      ],
      tip: 'Quer treinar algo fora da ficha? Use o botão "Treino Livre" logo abaixo na tela inicial.',
    ),
    _TutorialTopic(
      id: 'treino_biset',
      category: 'treino',
      isAdvanced: false,
      icon: Icons.link_rounded,
      color: Colors.deepOrange,
      title: 'Bi-set / Super-série (sem descanso entre exercícios)',
      subtitle: 'Alterne dois ou mais exercícios seguidos com fluidez',
      steps: [
        'Durante o treino ou ao montar um modelo, toque no menu de opções do exercício e escolha agrupar em bi-set/super-série.',
        'Ao concluir uma série do primeiro exercício, o app já leva direto para o exercício seguinte do par, sem iniciar o descanso longo no meio.',
        'Depois de concluir a série do último exercício do grupo, o timer de descanso começa normalmente e você volta para o primeiro.',
      ],
      tip: 'Ótimo para treinos de braço (ex.: bíceps + tríceps) ou quando você quer encurtar o tempo na academia.',
    ),
    _TutorialTopic(
      id: 'treino_livre_multi',
      category: 'treino',
      isAdvanced: false,
      icon: Icons.bolt_rounded,
      color: Colors.amber,
      title: 'Treino Livre com vários exercícios',
      subtitle: 'Monte um treino na hora e salve como modelo se gostar',
      steps: [
        'Na tela inicial, toque em "Treino Livre" e selecione um ou mais exercícios da lista.',
        'Defina quantas séries quer fazer de cada um e, se quiser, marque pares em bi-set.',
        'Se quiser reutilizar essa combinação depois, ative a opção para gerar um novo modelo a partir desse treino livre.',
      ],
      tip: 'Perfeito para dias fora da rotina ou quando a academia está cheia e você quer improvisar sem perder o registro.',
    ),
    _TutorialTopic(
      id: 'agenda_basico',
      category: 'agenda',
      isAdvanced: false,
      icon: Icons.calendar_today_rounded,
      color: Colors.orange,
      title: 'Organizar sua Agenda (Semana Fixa ou Lista Contínua)',
      subtitle: 'Escolha como seus treinos aparecem a cada dia',
      steps: [
        'Abra a aba Rotinas → Agenda para escolher entre Semana Fixa ou Lista Contínua.',
        'Na Semana Fixa, você define exatamente qual treino faz em cada dia (Seg a Dom).',
        'Na Lista Contínua, você monta blocos de treino em sequência (ex.: Bloco 1 → Bloco 2 → Bloco 3). Ao concluir um treino, o planejamento avança automaticamente para o próximo bloco (no máximo 1 bloco por dia, para não pular blocos se você fizer 2 treinos no mesmo dia).',
        'Se quiser navegar manualmente na Agenda, os botões Anterior e Próximo continuam avançando de treino em treino.',
        'Precisa descansar? Toque em "Descansar Hoje" para pausar sem perder sua sequência.',
      ],
      tip: 'Na Lista Contínua, cada bloco já mostra a previsão de quando deve cair — e o widget da tela inicial também acompanha a virada dos dias.',
    ),
    _TutorialTopic(
      id: 'modelos_basico',
      category: 'agenda',
      isAdvanced: false,
      icon: Icons.list_alt_rounded,
      color: Colors.deepOrange,
      title: 'Criar, categorizar e iniciar Modelos de Treino',
      subtitle: 'Monte suas fichas organizadas em cards e categorias',
      steps: [
        'Na aba Rotinas → Modelos, toque no botão "+" para criar uma nova ficha com exercícios, séries, carga e descanso.',
        'Crie categorias personalizadas (ex.: Casa, Academia, Superiores) e vincule cada modelo a uma categoria para filtrar com 1 toque.',
        'Os modelos ficam organizados em grade compacta de 2 colunas — toque em iniciar direto no card para ir na hora para a tela do treino.',
        'Para criar uma variação rápida de um treino existente, use o botão de Clonar ficha.',
      ],
      tip: 'Você também pode compartilhar sua ficha em texto/código ou importar uma pronta pelo botão de download.',
    ),
    _TutorialTopic(
      id: 'dieta_basico',
      category: 'dieta',
      isAdvanced: false,
      icon: Icons.restaurant_rounded,
      color: Colors.amber,
      title: 'Registrar refeições, água e jejum',
      subtitle: 'Acompanhe calorias, proteínas e hidratação',
      steps: [
        'Na aba Dieta → Refeições, toque em "+" para adicionar o que comeu (ou use seus favoritos).',
        'No topo da própria aba Refeições, toque em "+250ml" ou "+500ml" para registrar água sem trocar de aba.',
        'Na aba Jejum, escolha o protocolo (ex.: 16h) e acompanhe o cronômetro em tempo real.',
      ],
      tip: 'Se você come parecido durante a semana, toque em "Repetir Ontem" para copiar o dia inteiro ou só uma refeição em 1 toque.',
    ),
    _TutorialTopic(
      id: 'progresso_basico',
      category: 'progresso',
      isAdvanced: false,
      icon: Icons.bar_chart_rounded,
      color: Colors.blue,
      title: 'Ver Histórico, Estatísticas e Medidas',
      subtitle: 'Acompanhe sua consistência e evolução',
      steps: [
        'Na aba Progresso → Histórico, veja o Resumo do Mês (treinos, tonelagem e horas), alterne entre lista e calendário e exporte seu histórico em texto.',
        'Em Estatísticas, acompanhe volume por grupo muscular, mapa de calor corporal e evolução de cada exercício.',
        'Em Medidas, registre peso, gordura e circunferências usando o guia prático de medição — o app mostra automaticamente a diferença em relação à última medição.',
      ],
      tip: 'Use a busca no topo do Histórico para encontrar rapidamente a última vez que fez um exercício específico.',
    ),
    _TutorialTopic(
      id: 'progresso_semanal_conquistas',
      category: 'progresso',
      isAdvanced: false,
      icon: Icons.emoji_events_rounded,
      color: Colors.amber,
      title: 'Relatório Semanal & Conquistas',
      subtitle: 'Veja como foi sua semana e acompanhe suas medalhas',
      steps: [
        'Na tela inicial, toque no banner "Sua Semana" para abrir o Relatório Semanal acima das suas Conquistas.',
        'Navegue entre semanas com as setas e confira dias treinados, volume, tempo, séries, PRs e média de hidratação.',
        'Na linha do tempo de segunda a domingo, toque em qualquer dia treinado para expandir exercícios, cargas e séries.',
        'Logo abaixo, acompanhe os troféus anuais de sequência e todas as conquistas — sempre que desbloquear uma nova ao terminar um treino, o app avisa na hora.',
      ],
      tip: 'Use o botão de copiar no topo do Relatório Semanal para enviar seu resumo pronto para um personal ou IA.',
    ),
    _TutorialTopic(
      id: 'progresso_guia_medidas',
      category: 'progresso',
      isAdvanced: false,
      icon: Icons.straighten_rounded,
      color: Colors.indigo,
      title: 'Guia prático de Medidas Corporais',
      subtitle: 'Saiba exatamente onde posicionar a fita em cada medida',
      steps: [
        'Na aba Progresso → Medidas, ao registrar ou editar uma medida, toque no guia/tutorial do local desejado.',
        'Confira instruções simples sobre o ponto exato do corpo, se o músculo deve ficar contraído ou relaxado e como diferenciar cintura, abdômen e quadril.',
      ],
      tip: 'Tente medir sempre no mesmo horário do dia (por exemplo, pela manhã) para comparar sua evolução de forma justa.',
    ),
    _TutorialTopic(
      id: 'watch_basico',
      category: 'watch',
      isAdvanced: false,
      icon: Icons.watch_rounded,
      color: Colors.teal,
      title: 'Usar o app no Apple Watch (Básico)',
      subtitle: 'Treine direto pelo pulso com 1 toque',
      steps: [
        'Na tela inicial do Watch, toque no botão verde "INICIAR" no card Treino de Hoje.',
        'Durante o treino, o botão verde "✓ CONCLUIR SÉRIE" fica sempre visível sem precisar rolar a tela.',
        'Gire a Coroa Digital para ajustar peso ou tempo de descanso rapidamente.',
        'Deslize para a esquerda para abrir os Controles (Pausar, Finalizar, + Série, Trocar, Vibração) ou para a direita para ver Batimentos e Calorias.',
      ],
      tip: 'Abaixo do peso/reps no relógio, aparece "Última: XXkg × YY" com uma setinha verde quando você supera o treino anterior.',
    ),
    _TutorialTopic(
      id: 'widgets_basico',
      category: 'widgets',
      isAdvanced: false,
      icon: Icons.widgets_rounded,
      color: Colors.indigo,
      title: 'Adicionar Widgets no iPhone e no Apple Watch',
      subtitle: 'Veja seu treino de hoje e água sem abrir o app',
      steps: [
        'No iPhone: pressione a tela inicial, toque em "+" no canto superior esquerdo e busque por "Los Mooscles".',
        'Adicione os widgets de "Treino de Hoje" e "Água" (ambos atualizam e zeram automaticamente na virada do dia).',
        'No Apple Watch: pressione o mostrador → Editar → Complicações e escolha entre Treino & Streak, Água ou Treino de Hoje.',
      ],
      tip: 'No Apple Watch (watchOS 10+), o widget retangular de Água tem um botão "+250ml" clicável direto no widget!',
    ),

    // ================= AVANÇADOS =================
    _TutorialTopic(
      id: 'treino_progressao',
      category: 'treino',
      isAdvanced: true,
      icon: Icons.trending_up_rounded,
      color: Colors.green,
      title: 'Sugestão inteligente de subir carga & Atualizar ficha',
      subtitle: 'Sobrecarga progressiva automática sem fazer conta',
      steps: [
        'Quando você completou todas as séries com a carga atual no último treino, aparece um aviso verde sugerindo subir (+1 kg ou +2.5 kg).',
        'Toque em "Aplicar" para atualizar todas as séries pendentes daquele exercício em 1 toque.',
        'Ao finalizar o treino, se você mudou cargas ou séries, ative a opção "Atualizar metas da rotina base" no resumo para o próximo treino já começar atualizado.',
      ],
      tip: 'O app também detecta automaticamente quando você bate um novo recorde pessoal (PR) e destaca no resumo final.',
    ),
    _TutorialTopic(
      id: 'treino_falha_dropset',
      category: 'treino',
      isAdvanced: true,
      icon: Icons.local_fire_department_rounded,
      color: Colors.redAccent,
      title: 'Registrar Falha, Drop-Set, Anotações e Adiar Treino',
      subtitle: 'Controle detalhado de séries intensas e imprevistos',
      steps: [
        'Toque no ícone de falha na série para registrar até qual repetição você chegou à falha muscular.',
        'Use o menu de opções do exercício para adicionar séries extras, registrar drop-set ou abrir a Calculadora de Anilhas.',
        'Precisou interromper o treino no meio? Use "Adiar Treino" para retomá-lo exatamente de onde parou mais tarde.',
      ],
      tip: 'No Apple Watch, role um pouco abaixo do botão "CONCLUIR SÉRIE" para acessar ajustes rápidos (-2.5, -1, +1, +2.5 kg), repetir série anterior e registrar falha.',
    ),
    _TutorialTopic(
      id: 'biblioteca_hub_ia',
      category: 'agenda',
      isAdvanced: true,
      icon: Icons.auto_awesome_rounded,
      color: Colors.purple,
      title: 'Biblioteca inteligente & Hub do Exercício com IA',
      subtitle: 'Filtre recordes, exercícios nunca feitos e analise sua evolução',
      steps: [
        'Na aba Rotinas → Biblioteca, use os filtros rápidos "🏆 Com Recorde" e "Nunca feitos" além do filtro por músculo.',
        'Toque em qualquer exercício para abrir o Hub completo com carga máxima, 1RM estimado, última execução e gráfico de evolução.',
        'Toque em "Analisar com IA" dentro do Hub para receber insights personalizados sobre seu histórico naquele exercício.',
      ],
      tip: 'Você também pode cadastrar exercícios personalizados na Biblioteca caso sua academia tenha máquinas diferentes.',
    ),
    _TutorialTopic(
      id: 'live_activity_avancado',
      category: 'widgets',
      isAdvanced: true,
      icon: Icons.lock_clock_rounded,
      color: Colors.orange,
      title: 'Controlar o treino na Tela Bloqueada (Live Activity)',
      subtitle: 'Marque séries e ajuste descanso sem desbloquear o iPhone',
      steps: [
        'Assim que iniciar um treino, a Live Activity aparece automaticamente na Tela Bloqueada e na Dynamic Island.',
        'Durante o descanso, use os botões rápidos "-15s", "+15s" e "Pular" direto na Tela Bloqueada.',
        'Fora do descanso, você pode concluir a próxima série com 1 toque sem nem abrir o app.',
      ],
      tip: 'Se quiser ver o cronômetro enquanto usa outro app, basta olhar a Dynamic Island no topo da tela.',
    ),
    _TutorialTopic(
      id: 'watch_gestos_alwayson',
      category: 'watch',
      isAdvanced: true,
      icon: Icons.touch_app_rounded,
      color: Colors.cyan,
      title: 'Toque Duplo nos dedos & Tela Always-On no descanso',
      subtitle: 'Treine sem precisar encostar na tela com as mãos suadas',
      steps: [
        'No Apple Watch Series 9, 10 e Ultra 2+: junte polegar e indicador duas vezes para concluir a série atual, pular o descanso ou finalizar o treino.',
        'Ao abaixar o pulso durante o descanso, a tela Always-On continua mostrando a contagem regressiva e já antecipa a próxima série (ex.: S3 • 60kg × 12).',
        'No menu de Controles (deslizando para a esquerda), toque em "Vibração" para alternar entre Normal, Forte, Leve ou Desligada.',
      ],
      tip: 'Mesmo com o pulso abaixado, o relógio vibra com um toque duplo suave assim que o descanso termina.',
    ),
    _TutorialTopic(
      id: 'watch_offline_troca',
      category: 'watch',
      isAdvanced: true,
      icon: Icons.sync_rounded,
      color: Colors.teal,
      title: 'Treinar só com o Apple Watch (Offline) & Trocar Exercício',
      subtitle: 'Deixe o celular no armário sem perder nada',
      steps: [
        'Você pode iniciar, executar e finalizar qualquer treino sincronizado direto no Watch, mesmo sem o iPhone por perto.',
        'Se o aparelho estiver ocupado na academia, deslize para a esquerda → "Trocar" para substituir por outro exercício do mesmo grupo muscular.',
        'Use "+ Série" nos controles para adicionar uma série extra na hora, e "+250ml" no topo do timer de descanso para registrar água.',
        'Assim que você se aproximar do iPhone novamente, os treinos feitos offline sincronizam automaticamente (e um selo azul mostra se há algum aguardando envio).',
      ],
      tip: 'No resumo pós-treino do Watch, você já vê a comparação de volume total em relação à última vez que fez aquele treino.',
    ),
    _TutorialTopic(
      id: 'dieta_health_avancado',
      category: 'dieta',
      isAdvanced: true,
      icon: Icons.favorite_rounded,
      color: Colors.pinkAccent,
      title: 'Integração com Apple Health & Calorias Líquidas',
      subtitle: 'Combine gasto ativo, passos e dieta no mesmo painel',
      steps: [
        'Na aba Dieta → Refeições, toque no card do Apple Health (se ainda não estiver conectado) para autorizar a leitura de gasto calórico, passos e frequência cardíaca.',
        'O app passa a calcular automaticamente suas calorias líquidas do dia descontando as calorias queimadas nos treinos e atividades.',
      ],
      tip: 'Treinos feitos no Apple Watch gravam automaticamente no app Saúde / Fitness da Apple e fecham seus círculos de Atividade.',
    ),
    _TutorialTopic(
      id: 'progresso_exportar_texto',
      category: 'progresso',
      isAdvanced: true,
      icon: Icons.content_copy_rounded,
      color: Colors.blueAccent,
      title: 'Copiar histórico em texto (Personal ou IA)',
      subtitle: 'Exporte seus treinos recentes prontos para colar',
      steps: [
        'Na aba Progresso → Histórico, toque na opção de exportar/copiar histórico.',
        'Escolha quantos dias deseja incluir (ou todo o histórico) e confirme para copiar em formato de texto organizado.',
        'O texto inclui nome do treino, data, exercícios, séries e repetições — pronto para enviar ao personal ou analisar em uma IA.',
      ],
      tip: 'No Relatório Semanal (acessado pelo banner "Sua Semana"), também existe um botão rápido para copiar apenas aquela semana.',
    ),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final profileProvider = Provider.of<ProfileProvider>(context);
    final accentColor = ThemeUtils.getAdaptiveColor(
      profileProvider.currentProfile.colorAccent,
      isDark: isDark,
    );
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final textMuted = isDark ? Colors.white54 : const Color(0xFF6E6E73);
    final subtleBg = (isDark ? Colors.white : Colors.black).withOpacity(0.05);
    final subtleBorder = (isDark ? Colors.white : Colors.black).withOpacity(0.08);

    final query = _searchQuery.trim().toLowerCase();
    final filteredTopics = _topics.where((t) {
      // When searching by text, search across both Essential and Advanced so nothing is hidden
      final matchesLevel = query.isNotEmpty ||
          _level == _TutorialLevel.all ||
          (_level == _TutorialLevel.essential && !t.isAdvanced) ||
          (_level == _TutorialLevel.advanced && t.isAdvanced);
      final matchesCat = _selectedCategory == 'todas' || t.category == _selectedCategory;
      final matchesQuery = query.isEmpty ||
          t.title.toLowerCase().contains(query) ||
          t.subtitle.toLowerCase().contains(query) ||
          t.tip.toLowerCase().contains(query) ||
          t.steps.any((s) => s.toLowerCase().contains(query));
      return matchesLevel && matchesCat && matchesQuery;
    }).toList();

    final essentialCount = _topics.where((t) => !t.isAdvanced).length;
    final advancedCount = _topics.where((t) => t.isAdvanced).length;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0A0A0D) : const Color(0xFFF2F2F7),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: textPrimary,
        title: Text(
          "Tutorial & Guia do App",
          style: TextStyle(
            color: textPrimary,
            fontWeight: FontWeight.w900,
            fontSize: 17,
          ),
        ),
        centerTitle: false,
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Seletor de nível: Essencial primeiro, Avançado opcional
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: subtleBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: subtleBorder),
                    ),
                    child: Row(
                      children: [
                        _buildLevelTab(
                          label: "Essencial ($essentialCount)",
                          selected: _level == _TutorialLevel.essential,
                          accentColor: accentColor,
                          isDark: isDark,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _level = _TutorialLevel.essential);
                          },
                        ),
                        _buildLevelTab(
                          label: "Avançado ($advancedCount)",
                          selected: _level == _TutorialLevel.advanced,
                          accentColor: accentColor,
                          isDark: isDark,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _level = _TutorialLevel.advanced);
                          },
                        ),
                        _buildLevelTab(
                          label: "Todos",
                          selected: _level == _TutorialLevel.all,
                          accentColor: accentColor,
                          isDark: isDark,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _level = _TutorialLevel.all);
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Busca rápida
                  Container(
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: subtleBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: subtleBorder),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded, size: 18, color: textMuted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: (v) => setState(() => _searchQuery = v),
                            style: TextStyle(color: textPrimary, fontSize: 13),
                            decoration: InputDecoration(
                              hintText: "Buscar recurso (ex: relógio, falha, água, widget)...",
                              hintStyle: TextStyle(color: textMuted, fontSize: 12),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                        if (_searchQuery.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            child: Icon(Icons.close_rounded, size: 16, color: textMuted),
                          ),
                      ],
                    ),
                  ),

                  // Resumo em 60 segundos (carrossel rápido quando não está buscando)
                  if (query.isEmpty && _level != _TutorialLevel.advanced && _selectedCategory == 'todas') ...[
                    const SizedBox(height: 16),
                    Text(
                      "RESUMO EM 60 SEGUNDOS",
                      style: TextStyle(
                        color: textMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 112,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _quickSlides.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (context, idx) {
                          final slide = _quickSlides[idx];
                          return SizedBox(
                            width: 220,
                            child: GlassCard(
                              padding: const EdgeInsets.all(12),
                              borderColor: slide.color.withOpacity(0.28),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(slide.icon, color: slide.color, size: 18),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          slide.title,
                                          style: TextStyle(
                                            color: textPrimary,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    slide.desc,
                                    style: TextStyle(
                                      color: textMuted,
                                      fontSize: 11,
                                      height: 1.35,
                                    ),
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],

                  const SizedBox(height: 14),

                  // Filtros por área
                  SizedBox(
                    height: 34,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _categories.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final (id, label) = _categories[index];
                        final isSelected = _selectedCategory == id;
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedCategory = id);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: isSelected ? accentColor.withOpacity(0.18) : subtleBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected ? accentColor : subtleBorder,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              label,
                              style: TextStyle(
                                color: isSelected ? accentColor : textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (filteredTopics.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
                child: Column(
                  children: [
                    Icon(Icons.search_off_rounded, size: 36, color: textMuted),
                    const SizedBox(height: 10),
                    Text(
                      "Nenhum guia encontrado para essa busca.",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: textMuted, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final topic = filteredTopics[index];
                    final isExpanded = _expandedIds.contains(topic.id);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            if (isExpanded) {
                              _expandedIds.remove(topic.id);
                            } else {
                              _expandedIds.add(topic.id);
                            }
                          });
                        },
                        child: GlassCard(
                          padding: const EdgeInsets.all(14),
                          borderColor: isExpanded
                              ? topic.color.withOpacity(0.45)
                              : subtleBorder,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(9),
                                    decoration: BoxDecoration(
                                      color: topic.color.withOpacity(0.14),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(topic.icon, color: topic.color, size: 20),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: (topic.isAdvanced ? Colors.purpleAccent : Colors.green)
                                                    .withOpacity(0.14),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                topic.isAdvanced ? "AVANÇADO" : "ESSENCIAL",
                                                style: TextStyle(
                                                  color: topic.isAdvanced
                                                      ? (isDark ? Colors.purpleAccent : Colors.purple)
                                                      : (isDark ? Colors.greenAccent : const Color(0xFF1E8E3E)),
                                                  fontSize: 8,
                                                  fontWeight: FontWeight.w900,
                                                  letterSpacing: 0.6,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          topic.title,
                                          style: TextStyle(
                                            color: textPrimary,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          topic.subtitle,
                                          style: TextStyle(color: textMuted, fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    isExpanded
                                        ? Icons.keyboard_arrow_up_rounded
                                        : Icons.keyboard_arrow_down_rounded,
                                    color: textMuted,
                                    size: 22,
                                  ),
                                ],
                              ),
                              if (isExpanded) ...[
                                const SizedBox(height: 12),
                                Divider(color: subtleBorder, height: 1),
                                const SizedBox(height: 12),
                                ...List.generate(topic.steps.length, (sIdx) {
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          width: 20,
                                          height: 20,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: topic.color.withOpacity(0.16),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Text(
                                            "${sIdx + 1}",
                                            style: TextStyle(
                                              color: topic.color,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            topic.steps[sIdx],
                                            style: TextStyle(
                                              color: textPrimary.withOpacity(0.9),
                                              fontSize: 12.5,
                                              height: 1.4,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                                const SizedBox(height: 4),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: accentColor.withOpacity(0.10),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: accentColor.withOpacity(0.25)),
                                  ),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Icon(Icons.lightbulb_outline_rounded, size: 16, color: accentColor),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          topic.tip,
                                          style: TextStyle(
                                            color: textPrimary.withOpacity(0.88),
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            height: 1.35,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                  childCount: filteredTopics.length,
                ),
              ),
            ),

          // CTA no final da aba Essencial convidando a explorar Recursos Avançados
          if (_level == _TutorialLevel.essential && query.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 36),
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    setState(() {
                      _level = _TutorialLevel.advanced;
                      _selectedCategory = 'todas';
                    });
                  },
                  child: GlassCard(
                    padding: const EdgeInsets.all(16),
                    borderColor: Colors.purpleAccent.withOpacity(0.35),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.purpleAccent.withOpacity(0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.auto_awesome_rounded, color: Colors.purpleAccent, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Quer dominar tudo?",
                                style: TextStyle(color: textPrimary, fontSize: 14, fontWeight: FontWeight.w900),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                "Explorar $advancedCount recursos avançados (IA, Toque Duplo, Offline, Live Activity...)",
                                style: TextStyle(color: textMuted, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.arrow_forward_rounded, color: Colors.purpleAccent, size: 20),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else
            const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
      ),
    );
  }

  Widget _buildLevelTab({
    required String label,
    required bool selected,
    required Color accentColor,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: selected
                ? (isDark ? accentColor.withOpacity(0.22) : Colors.white)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: selected && isDark
                ? Border.all(color: accentColor.withOpacity(0.5))
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selected
                  ? (isDark ? accentColor : const Color(0xFF1C1C1E))
                  : (isDark ? Colors.white54 : const Color(0xFF6E6E73)),
              fontSize: 11,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}
