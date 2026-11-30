# 👓 Uma PESSOA da base de clientes da loja (30/11/2026). Vem da relação de
# clientes do SavWin (Otica::BaseImport) e é a fonte da tela "Clientes"
# (Otica::CustomerBase). O contato do CRM é um por celular: quando a família
# divide o número, só um é o titular (`holder`) e os outros apontam para o
# mesmo contato. `document` guarda o CPF (11 dígitos) ou o CNPJ (14), sem pontuação.
# == Schema Information
#
# Table name: otica_customers
#
#  id                  :bigint           not null, primary key
#  birthdate           :date
#  city                :string           default(""), not null
#  code                :string           default(""), not null
#  document            :string           default(""), not null
#  holder              :boolean          default(TRUE), not null
#  last_purchase_on    :date
#  last_purchase_value :decimal(12, 2)
#  lens                :string           default(""), not null
#  name                :string           default(""), not null
#  neighborhood        :string           default(""), not null
#  phone               :string
#  phone_status        :string           default("ok"), not null
#  purchases_count     :integer          default(0), not null
#  registered_by       :string           default(""), not null
#  registered_on       :date
#  sex                 :string           default(""), not null
#  source              :string           default("savwin"), not null
#  state               :string           default(""), not null
#  total_spent         :decimal(12, 2)   default(0.0), not null
#  zip                 :string           default(""), not null
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  account_id          :bigint           not null
#  contact_id          :bigint
#
# Indexes
#
#  index_otica_customers_on_account_id                       (account_id)
#  index_otica_customers_on_account_id_and_document          (account_id,document)
#  index_otica_customers_on_account_id_and_last_purchase_on  (account_id,last_purchase_on)
#  index_otica_customers_on_account_id_and_source_and_code   (account_id,source,code) UNIQUE
#  index_otica_customers_on_contact_id                       (contact_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#
class Otica::Customer < ApplicationRecord
  self.table_name = 'otica_customers'

  PHONE_STATUSES = %w[ok fixo vazio invalido].freeze

  belongs_to :account
  belongs_to :contact, class_name: '::Contact', optional: true

  validates :code, presence: true, uniqueness: { scope: [:account_id, :source] }
  validates :phone_status, inclusion: { in: PHONE_STATUSES }

  def age(today = Date.current)
    Otica::BaseSegments.age(birthdate, today)
  end
end
