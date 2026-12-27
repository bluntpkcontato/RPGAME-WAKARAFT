extends RefCounted
## O NetworkManager escreve aqui; os sistemas do jogo só leem. Fica fora do autoload para que
## eles possam ser carregados sozinhos (testes e ferramentas).
static var serving := false   # este processo é o servidor do mundo online
static var mmo := false       # sessão online, no servidor ou no jogo
