// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface ITradingRestric {
    struct TradeLimit {
        uint256 maxTxAmount;
        uint256 maxWalletAmount;
        uint256 dailySellLimit;
        bool limitsEnabled;
    }

    struct TradeData {
        mapping(address => uint256) lastSellTime;
        mapping(address => uint256) dailySellAmount;
        mapping(address => uint256) dailyTxCount;
        mapping(address => uint256) lastTxTime;
    }

    // 事件
    event TradingLimited(address indexed account, uint256 amount, string reason);
    event TradeLimitUpdated(
        uint256 maxTxAmount,
        uint256 maxWalletAmount,
        uint256 dailySellLimit,
        bool limitsEnabled
    );
    event BlacklistUpdated(address indexed account, bool blacklisted);
    event WhitelistUpdated(address indexed account, bool whitelisted);

    // 获取交易限制配置
    function getTradeLimit() external view returns (TradeLimit memory);

    // 验证交易限制
    function validateTradeLimits(
        address from,
        address to,
        uint256 amount,
        address uniswapPair,
        uint256 balanceOfTo
    ) external;

    // 设置交易限制
    function setTradeLimits(
        uint256 _maxTxAmount,
        uint256 _maxWalletAmount,
        uint256 _dailySellLimit,
        bool _limitsEnabled
    ) external;

    // 设置黑名单
    function setBlacklist(address account, bool blacklisted) external;

    // 设置白名单（限制排除）
    function setWhitelist(address account, bool whitelisted) external;

    // 检查是否在黑名单中
    function isBlacklisted(address account) external view returns (bool);

    // 检查是否在白名单中
    function isWhitelisted(address account) external view returns (bool);

    // 获取账户交易数据
    function getAccountTradeData(address account) external view returns (
        uint256 lastSellTime,
        uint256 dailySellAmount,
        uint256 dailyTxCount,
        uint256 lastTxTime
    );
            // 授权合约管理函数
    function authorizeContract(address _contract) external;
    // 撤销合约授权管理函数
    function revokeContract(address _contract) external;

}
