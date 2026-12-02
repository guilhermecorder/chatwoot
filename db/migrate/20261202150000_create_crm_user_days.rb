# 👣 ITEM 455 (02/12/2026, CEVICO · Dashboard dos Agentes 2.0): "a mesma tecnologia da LIFE". Um registro por pessoa
# por dia: o 1º e o último acesso ao sistema (qualquer chamada da tela), para mostrar a que horas cada atendente
# entra no sistema. Igual à tabela da LIFE (27/11). Só existe dali para frente: o passado não tem esse dado.
class CreateCrmUserDays < ActiveRecord::Migration[7.1]
  def change
    create_table :crm_user_days do |t|
      t.references :account, null: false, foreign_key: true, index: false
      t.bigint :user_id, null: false
      t.date :day, null: false
      t.datetime :first_seen_at, null: false
      t.datetime :last_seen_at, null: false
      t.integer :hits, null: false, default: 1
      t.timestamps
    end
    add_index :crm_user_days, %i[account_id user_id day], unique: true
    add_index :crm_user_days, %i[account_id day]
  end
end
