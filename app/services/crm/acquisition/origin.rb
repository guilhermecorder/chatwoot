# 🧭 item 446 (01/12) — a ORIGEM em todos os indicadores do Meu Painel 3.
# Pedido do Guilherme: nas gavetas (Chegaram, Conversaram, Orçamentos, Agendaram,
# Confirmaram, Compareceram, Indicações, Fecharam, Cirurgias…) ver "quem veio de
# qual caixa de entrada". Cada etapa: o total (bate com o `valor` da Jornada no
# mesmo período), a divisão pelas 5 fontes e pelas caixas de entrada, sempre com a
# base de comparação. Sem dinheiro: vale para quem vê o painel completo.
# 🧭 item 451 (02/12): a fonte vem do rastro (6 fontes, com "Parceiros e indicação" e
# "Sem origem"), cada etapa traz os MOTIVOS de quem ficou sem origem, e entram a turma
# da cirurgia (indicacao_tm, fecharam_tm, operaram_tm) e as cirurgias marcadas.
class Crm::Acquisition::Origin
  FONTES = Crm::Acquisition::Fontes
  MAX_INBOXES = 8
  OTHER_INBOXES = ['outras', 'Outras caixas'].freeze

  def initialize(account:, since:, until_at:, compare:)
    @people = Crm::Acquisition::People.new(account: account, since: since, until_at: until_at, compare: compare)
    @since = since
    @until_at = until_at
    @compare = compare
  end

  def call
    @people.classify!
    {
      periodo: FONTES.periodo(@since, @until_at),
      comparacao: @compare.to_h,
      fontes: FONTES.list,
      etapas: Crm::Acquisition::People::KEYS.index_with { |key| etapa(key) }
    }
  end

  private

  def etapa(key)
    cur = @people.events(key).map(&:first)
    prev = @people.events(key, :antes).map(&:first)
    { total: cur.size, anterior: prev.size, fontes: fontes_json(cur, prev), caixas: caixas_json(cur, prev), motivos: motivos_json(cur) }
  end

  # [{ key:, label:, valor: }] da fatia "Sem origem", maior primeiro, sem os zerados
  def motivos_json(cur)
    found = cur.filter_map { |id| @people.motivo_of(id) if @people.fonte_of(id) == 'outros' }.tally
    Crm::Acquisition::Rastro::MOTIVOS.filter_map { |key, label| { key: key, label: label, valor: found[key] } if found[key].to_i.positive? }
                                     .sort_by { |row| -row[:valor] }
  end

  def fontes_json(cur, prev)
    now = cur.map { |id| @people.fonte_of(id) }.tally
    before = prev.map { |id| @people.fonte_of(id) }.tally
    FONTES::KEYS.index_with { |fonte| { valor: now[fonte].to_i, anterior: before[fonte].to_i } }
  end

  # as caixas do maior para o menor; passou de 8, o resto soma em "Outras caixas"
  def caixas_json(cur, prev)
    rows = inbox_rows(cur, prev)
    return rows if rows.size <= MAX_INBOXES

    rest = rows.drop(MAX_INBOXES)
    rows.first(MAX_INBOXES) << { key: OTHER_INBOXES.first, label: OTHER_INBOXES.last,
                                 valor: rest.sum { |row| row[:valor] }, anterior: rest.sum { |row| row[:anterior] } }
  end

  def inbox_rows(cur, prev)
    now = cur.map { |id| @people.inbox_of(id) }.tally
    before = prev.map { |id| @people.inbox_of(id) }.tally
    rows = (now.keys | before.keys).map do |key, label|
      { key: key, label: label, valor: now[[key, label]].to_i, anterior: before[[key, label]].to_i }
    end
    rows.sort_by { |row| [-row[:valor], -row[:anterior], row[:label].to_s] }
  end
end
