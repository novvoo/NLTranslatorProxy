#!/bin/bash

echo "🚀 启动 NLTranslator Proxy..."

# 检查是否已编译
if [ ! -f ".build/release/NLTranslatorProxy" ]; then
    echo "📦 首次运行，正在编译..."
    swift build -c release
fi

# 启动服务
.build/release/NLTranslatorProxy
