#!/bin/bash

echo "🚀 启动 NLTranslator Proxy..."

# 检查是否已编译
swift build -c release

# 启动服务
.build/release/NLTranslatorProxy
