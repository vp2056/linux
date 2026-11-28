#!/bin/bash
set -e

# ==========================================
# CONFIGURAÇÕES DA SUA CRIPTOMOEDA (BASE BITCOIN)
# ==========================================
NOME_MOEDA="MinhaMoeda"
NOME_MINUSCULO="minhamoeda"
TICKER="MMO"
FRASE_GENESIS="Jornal 28/Nov/2026 - Lancamento da rede MinhaMoeda"
PORTA_P2P="18333"
PORTA_RPC="18332"
RECOMPENSA_BLOCO="50"
TEMPO_BLOCO="600" # em segundos (600s = 10 min padrão Bitcoin)

echo ">>> [1/5] Instalando dependências do sistema (Ubuntu)..."
sudo apt-get update
sudo apt-get install -y build-essential libtool autotools-dev automake pkg-config \
    bsdmainutils python3 python3-pip libssl-dev libevent-dev libboost-dev \
    libsqlite3-dev libminiupnpc-dev libnatpmp-dev libzmq3-dev systemtap-sdt-dev git

echo ">>> [2/5] Clonando código-fonte oficial do Bitcoin Core (v27.0)..."
if [ ! -d "$NOME_MINUSCULO" ]; then
    git clone --depth 1 --branch v27.0 https://github.com/bitcoin/bitcoin.git "$NOME_MINUSCULO"
fi
cd "$NOME_MINUSCULO"

echo ">>> [3/5] Aplicando identidade, portas e consenso..."
# Substituições de nome e ticker nos arquivos-fonte
find src/ -type f \( -name "*.cpp" -o -name "*.h" \) -exec sed -i "s/Bitcoin/$NOME_MOEDA/g" {} +
find src/ -type f \( -name "*.cpp" -o -name "*.h" \) -exec sed -i "s/bitcoin/$NOME_MINUSCULO/g" {} +
find src/ -type f \( -name "*.cpp" -o -name "*.h" \) -exec sed -i "s/BTC/$TICKER/g" {} +

# Alterando portas padrão (Mainnet P2P: 8333 -> PORTA_P2P | RPC: 8332 -> PORTA_RPC)
sed -i "s/nDefaultPort = 8333;/nDefaultPort = $PORTA_P2P;/g" src/kernel/chainparams.cpp
sed -i "s/defaultBaseParams->nRPCPort = 8332;/defaultBaseParams->nRPCPort = $PORTA_RPC;/g" src/chainparamsbase.cpp

# Alterando recompensa inicial por bloco e tempo alvo entre blocos
sed -i "s/CAmount nSubsidy = 50 \* COIN;/CAmount nSubsidy = $RECOMPENSA_BLOCO * COIN;/g" src/validation.cpp
sed -i "s/consensus.nPowTargetSpacing = 10 \* 60;/consensus.nPowTargetSpacing = $TEMPO_BLOCO;/g" src/kernel/chainparams.cpp

# Desativando DNS Seeds oficiais do Bitcoin para isolar sua rede
sed -i 's/vSeeds.emplace_back/\/\/ vSeeds.emplace_back/g' src/kernel/chainparams.cpp

# Alterando os Magic Bytes (pchMessageStart) para evitar colisão de pacotes na rede
sed -i 's/pchMessageStart\[0\] = 0xf9;/pchMessageStart[0] = 0xfa;/g' src/kernel/chainparams.cpp
sed -i 's/pchMessageStart\[1\] = 0xbe;/pchMessageStart[1] = 0xce;/g' src/kernel/chainparams.cpp

echo ">>> [4/5] Criando e executando gerador de Bloco Gênese (SHA-256d)..."
cd ..
cat << 'EOF' > gerar_genesis.py
import hashlib, struct, time, sys

def sha256d(b):
    return hashlib.sha256(hashlib.sha256(b).digest()).digest()

def create_genesis(timestamp_str, pubkey_hex, nTime, nBits):
    pszTimestamp = timestamp_str.encode('utf-8')
    # ScriptSig padrão do Bloco Gênese do Bitcoin
    scriptSig = b'\x04\xff\xff\x00\x1d\x01\x04' + bytes([len(pszTimestamp)]) + pszTimestamp
    pubkey = bytes.fromhex(pubkey_hex)
    scriptPubKey = bytes([len(pubkey)]) + pubkey + b'\xac' # OP_CHECKSIG

    tx = (
        struct.pack("<I", 1) + # version
        b'\x01' + # vin count
        b'\x00' * 32 + # prevout hash
        b'\xff\xff\xff\xff' + # prevout n
        bytes([len(scriptSig)]) + scriptSig +
        b'\xff\xff\xff\xff' + # sequence
        b'\x01' + # vout count
        struct.pack("<Q", 50 * 100000000) + # recompensa (50 moedas em satoshis)
        bytes([len(scriptPubKey)]) + scriptPubKey +
        struct.pack("<I", 0) # locktime
    )
    merkle_root = sha256d(tx)
    print(f"Merkle Root: {merkle_root[::-1].hex()}")
    print(f"Timestamp (nTime): {nTime}")
    print("Minerando Bloco Gênese em SHA-256d...")

    target = (nBits & 0xffffff) * (1 << (8 * ((nBits >> 24) - 3)))
    nonce = 0
    while True:
        header = (
            struct.pack("<I", 1) +
            b'\x00' * 32 +
            merkle_root +
            struct.pack("<I", nTime) +
            struct.pack("<I", nBits) +
            struct.pack("<I", nonce)
        )
        block_hash = sha256d(header)[::-1]
        if int.from_bytes(block_hash, 'big') < target:
            print(f"\n=== BLOCO GÊNESE ENCONTRADO ===")
            print(f"nTime:        {nTime}")
            print(f"nNonce:       {nonce}")
            print(f"Merkle Root:  {merkle_root[::-1].hex()}")
            print(f"Genesis Hash: {block_hash.hex()}")
            print(f"===============================")
            break
        nonce += 1

if __name__ == "__main__":
    frase = sys.argv[1]
    # Chave pública padrão de exemplo (Satoshi) - pode ser substituída por uma sua
    pubkey = "04678afdb0fe5548271967f1a67130b7105cd6a828e03909a67962e0ea1f61deb649f6bc3f4cef38c4f35504e51ec112de5c384df7ba0b8d578a4c702b6bf11d5f"
    # Dificuldade inicial 0x1e0ffff0 permite minerar o Bloco 0 rapidamente em CPU
    create_genesis(frase, pubkey, int(time.time()), 0x1e0ffff0)
EOF

python3 gerar_genesis.py "$FRASE_GENESIS"

echo ">>> [5/5] Script concluído!"
echo "Edite o arquivo '$NOME_MINUSCULO/src/kernel/chainparams.cpp' com os valores acima antes de compilar."