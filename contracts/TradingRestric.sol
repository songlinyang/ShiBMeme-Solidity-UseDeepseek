// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ITradingRestric} from "./interfaces/ITradingRestric.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
contract TradingRestric is ITradingRestric, Ownable {
    // 交易限制配置
    TradeLimit private _tradeLimit;
    
    // 交易数据存储
    TradeData private _tradeData;
    
    // 黑名单映射
    mapping(address => bool) private _isBlacklisted;
    
    // 白名单映射（限制排除）
    mapping(address => bool) private _isWhitelisted;

    mapping(address => bool) public authorizedContracts;

    constructor(
        uint256 _maxTxAmount,
        uint256 _maxWalletAmount,
        uint256 _dailySellLimit,
        bool _limitsEnabled
    ) Ownable(msg.sender) {
        _tradeLimit = TradeLimit({
            maxTxAmount: _maxTxAmount,
            maxWalletAmount: _maxWalletAmount,
            dailySellLimit: _dailySellLimit,
            limitsEnabled: _limitsEnabled
        });

        // 默认将合约所有者和合约地址加入白名单
        _isWhitelisted[owner()] = true;
        _isWhitelisted[address(this)] = true;
    }
    modifier onlyAuthorized() {
        require(authorizedContracts[msg.sender] || msg.sender == owner(), "Not authorized");
        _;
    }
    // 授权合约管理函数
    function authorizeContract(address _contract) external onlyOwner {
        authorizedContracts[_contract] = true;
    }
    // 撤销合约授权管理函数
    function revokeContract(address _contract) external onlyOwner {
        authorizedContracts[_contract] = false;
    }
    // 获取交易限制配置
    function getTradeLimit() external view override returns (TradeLimit memory) {
        return _tradeLimit;
    }

    // 验证交易限制
    function validateTradeLimits(
        address from,
        address to,
        uint256 amount,
        address uniswapPair,
        uint256 balanceOfTo
    ) external override {
        if (!_tradeLimit.limitsEnabled || _isWhitelisted[from]) {
            return;
        }

        // 检查黑名单
        require(!_isBlacklisted[from] && !_isBlacklisted[to], "Account blacklisted");

        // 检查单笔交易最大额度
        if (from != owner() && to != owner()) {
            require(amount <= _tradeLimit.maxTxAmount, "Transfer amount exceeds max transaction limit");
        }

        // 检查钱包最大持有量（仅对接收方）
        if (to != address(0) && to != uniswapPair && !_isWhitelisted[to]) {
            require(
                balanceOfTo + amount <= _tradeLimit.maxWalletAmount,
                "Transfer amount exceeds max wallet limit"
            );
        }

        // 检查每日卖出限制
        if (to == uniswapPair && !_isWhitelisted[from]) {
            uint256 currentDay = block.timestamp / 1 days;
            uint256 lastSellDay = _tradeData.lastSellTime[from] / 1 days;
            
            if (currentDay > lastSellDay) {
                // 新的一天，重置卖出金额
                _tradeData.dailySellAmount[from] = 0;
            }
            
            require(
                _tradeData.dailySellAmount[from] + amount <= _tradeLimit.dailySellLimit,
                "Daily sell limit exceeded"
            );
            
            _tradeData.dailySellAmount[from] += amount;
            _tradeData.lastSellTime[from] = block.timestamp;
        }

        // 更新交易计数（防止高频交易）
        uint256 currentTxDay = block.timestamp / 1 days;
        uint256 lastTxDay = _tradeData.lastTxTime[from] / 1 days;
        
        if (currentTxDay > lastTxDay) {
            // 新的一天，重置交易计数
            _tradeData.dailyTxCount[from] = 0;
        }
        
        _tradeData.dailyTxCount[from]++;
        _tradeData.lastTxTime[from] = block.timestamp;
    }

    // 设置交易限制
    function setTradeLimits(
        uint256 _maxTxAmount,
        uint256 _maxWalletAmount,
        uint256 _dailySellLimit,
        bool _limitsEnabled
    ) external override onlyAuthorized {
        _tradeLimit.maxTxAmount = _maxTxAmount;
        _tradeLimit.maxWalletAmount = _maxWalletAmount;
        _tradeLimit.dailySellLimit = _dailySellLimit;
        _tradeLimit.limitsEnabled = _limitsEnabled;

        emit TradeLimitUpdated(_maxTxAmount, _maxWalletAmount, _dailySellLimit, _limitsEnabled);
    }

    // 设置黑名单
    function setBlacklist(address account, bool blacklisted) external override onlyAuthorized {
        _isBlacklisted[account] = blacklisted;
        emit BlacklistUpdated(account, blacklisted);
    }

    // 设置白名单（限制排除）
    function setWhitelist(address account, bool whitelisted) external override onlyAuthorized {
        _isWhitelisted[account] = whitelisted;
        emit WhitelistUpdated(account, whitelisted);
    }

    // 检查是否在黑名单中
    function isBlacklisted(address account) external view override returns (bool) {
        return _isBlacklisted[account];
    }

    // 检查是否在白名单中
    function isWhitelisted(address account) external view override returns (bool) {
        return _isWhitelisted[account];
    }

    // 获取账户交易数据
    function getAccountTradeData(address account) external view override returns (
        uint256 lastSellTime,
        uint256 dailySellAmount,
        uint256 dailyTxCount,
        uint256 lastTxTime
    ) {
        return (
            _tradeData.lastSellTime[account],
            _tradeData.dailySellAmount[account],
            _tradeData.dailyTxCount[account],
            _tradeData.lastTxTime[account]
        );
    }

    // 应急函数：重置账户交易数据（仅用于紧急情况）
    function emergencyResetAccountData(address account) external onlyOwner {
        _tradeData.lastSellTime[account] = 0;
        _tradeData.dailySellAmount[account] = 0;
        _tradeData.dailyTxCount[account] = 0;
        _tradeData.lastTxTime[account] = 0;
    }
}
