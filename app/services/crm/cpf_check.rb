# 🪪 CPF NA FICHA (27/11/2026 · LIFE, pedido do Guilherme: "seria importante a IA pedir o CPF… é uma das etapas").
# O Cássio (conversa #111) mandou um CPF com número errado e só depois avisou "eu errei o CPF". Aqui a IA confere
# o número na hora de anotar (11 números + os 2 dígitos verificadores; CNPJ de 14 números passa) e, se não
# conferir, pede de novo, sem repetir o número na conversa.
#
# O valor pode ter mais de um documento, separados por " / " (casal, sócio), e um comentário ("(confirmado)").
# Nas notas internas e no registro do agente o número aparece mascarado (só os 4 últimos números).
module Crm::CpfCheck
  module_function

  DOC = /\d[\d.\-\s]{9,20}\d/

  # nil = ok; texto = o que a IA deve fazer
  def problem(text)
    docs = text.to_s.split(%r{\s+/\s*|\s*/\s+}).map { |part| part.scan(/\d/).join }.reject(&:empty?)
    return 'Não veio número de CPF. Só anote o CPF quando o cliente mandar o número.' if docs.empty?
    return nil if docs.all? { |digits| digits.length == 14 || valid_cpf?(digits) }

    'Esse CPF não confere (falta número ou um dígito está errado). Não anote, não abra tarefa e não chame humano ' \
      'agora: peça com educação para ele conferir e mandar de novo, sem repetir o número na conversa.'
  end

  def valid_cpf?(digits)
    return false unless digits.length == 11 && digits.squeeze.length > 1

    nums = digits.chars.map(&:to_i)
    check_digit(nums.first(9), 10) == nums[9] && check_digit(nums.first(10), 11) == nums[10]
  end

  def check_digit(nums, weight)
    sum = nums.each_with_index.sum { |n, i| n * (weight - i) }
    rest = (sum * 10) % 11
    rest == 10 ? 0 : rest
  end

  # "529.982.247-25 (confirmado)" → "***.***.*47-25 (confirmado)"
  def mask(text)
    text.to_s.gsub(DOC) do |doc|
      keep = 4
      seen = 0
      doc.reverse.chars.map { |c| c.match?(/\d/) && (seen += 1) > keep ? '*' : c }.join.reverse
    end
  end
end
