extends Node
## Authoritative-driven client economy state cache.
## Balances are strictly read-only on the client and updated only by verified server payloads.

signal balances_updated(gold: int, diamond: int, tickets: int)

var gold_balance: int = 0
var diamond_balance: int = 0
var ticket_balance: int = 0


func apply_server_balances(currencies: Dictionary) -> void:
	gold_balance = int(currencies.get("gold_balance", gold_balance))
	diamond_balance = int(currencies.get("diamond_balance", diamond_balance))
	ticket_balance = int(currencies.get("ticket_balance", ticket_balance))
	balances_updated.emit(gold_balance, diamond_balance, ticket_balance)
