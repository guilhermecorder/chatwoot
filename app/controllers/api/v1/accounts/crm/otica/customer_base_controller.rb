# 👥 CLIENTES DA LOJA (30/11/2026): a análise da base de clientes da ótica
# (Otica::CustomerBase) — quem são, quando compraram, quanto gastam, onde
# moram, os lotes prontos no funil de pós-venda — e a lista de pessoas com
# filtros. Só leitura; quem vê é decidido pelo nó otica.analise.
class Api::V1::Accounts::Crm::Otica::CustomerBaseController < Api::V1::Accounts::BaseController
  include Crm::AccessControl

  def show
    render json: Otica::CustomerBase.new(Current.account).summary
  end

  def people
    filters = params.permit(:segment, :age, :sex, :neighborhood, :ticket, :purchases, :phone, :birthday, :q, :sort).to_h
    render json: Otica::CustomerBase.new(Current.account).people(filters, page: params[:page].to_i)
  end
end
