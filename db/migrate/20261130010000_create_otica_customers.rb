# 👓 SUA ÓTICA — CADASTRO DE CLIENTES DA LOJA (30/11/2026): uma linha por
# PESSOA que já comprou (a relação de clientes do SavWin), mesmo quem divide o
# celular com a família ou não tem celular. O contato do CRM continua sendo um
# por celular; aqui fica a pessoa, com o que a análise de clientes precisa
# (nascimento, sexo, bairro, última compra, quantas compras, quanto gastou).
# `document` = CPF (ou CNPJ) só com os dígitos, pedido do Guilherme em 30/11
# para pesquisas futuras; a tela mostra mascarado.
# Reversível (só create_table).
class CreateOticaCustomers < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    create_table :otica_customers do |t|
      t.references :account, null: false, foreign_key: true
      t.bigint :contact_id
      t.string :source, null: false, default: 'savwin'
      t.string :code, null: false, default: ''
      t.string :name, null: false, default: ''
      t.string :document, null: false, default: ''
      t.string :phone
      t.string :phone_status, null: false, default: 'ok'
      t.boolean :holder, null: false, default: true
      t.date :birthdate
      t.string :sex, null: false, default: ''
      t.string :neighborhood, null: false, default: ''
      t.string :city, null: false, default: ''
      t.string :state, null: false, default: ''
      t.string :zip, null: false, default: ''
      t.date :registered_on
      t.string :registered_by, null: false, default: ''
      t.date :last_purchase_on
      t.decimal :last_purchase_value, precision: 12, scale: 2
      t.integer :purchases_count, null: false, default: 0
      t.decimal :total_spent, precision: 12, scale: 2, null: false, default: 0
      t.string :lens, null: false, default: ''
      t.timestamps
    end
    add_index :otica_customers, [:account_id, :source, :code], unique: true
    add_index :otica_customers, [:account_id, :last_purchase_on]
    add_index :otica_customers, :contact_id
    add_index :otica_customers, [:account_id, :document]
  end
end
