// SPDX-License-Identifier: MIT
pragma solidity ^0.8;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Address} from "@openzeppelin/contracts/utils/Address.sol";

// import {HandlerManager} from "./HandlerManager.sol";
import {IHandlerManager} from "./interfaces/IHandlerManager.sol";
import {ITaxHandler} from "./interfaces/ITaxHandler.sol";
import {ITreasuryHandler} from "./interfaces/ITreasuryHandler.sol";
import {ITradingRestric} from "./interfaces/ITradingRestric.sol";
import "hardhat/console.sol";
/**
 * @title ShibMeme代币主合约
 * @dev 基于ERC20标准的主代币合约，集成税务、交易限制和流动性管理功能
 * 通过处理器管理器模式实现模块化功能扩展
 */
contract ShibMemeToken is ERC20, Ownable {
    using Address for address payable;

    // 处理器管理器合约实例，负责协调所有功能模块
    IHandlerManager public handlerManager;

    // 事件定义
    event HandlerManagerChanged(address indexed oldManager, address indexed newManager);
    event TradingLimited(address indexed account, uint256 amount, string reason);

    /**
     * @dev 初始化函数，用于可升级合约
     * @param name 代币名称
     * @param symbol 代币符号
     * @param totalSupply 代币总供应量（不包含小数位数）
     * @param _taxWallet 税务钱包地址（预留参数）
     * @param _liquidityWallet 流动性钱包地址（预留参数）
     * @param _uniswapRouter Uniswap路由器地址（预留参数）
    */

     constructor(
        string memory name,
        string memory symbol,
        uint256 totalSupply,
        address _taxWallet,
        address _liquidityWallet,
        address _uniswapRouter,
        address _handlerManager
    ) ERC20(name, symbol) Ownable(msg.sender) {
        // 创建处理器管理器实例，负责协调所有功能模块
        handlerManager = IHandlerManager(_handlerManager);
        // 创建处理器管理器实例，负责协调所有功能模块
        // _mint(msg.sender, totalSupply * 10 ** decimals());
        
        // 初始化代币供应，考虑小数位数（跳过处理器检查）
        _mintDirect(msg.sender, totalSupply * 10 ** decimals());
    } 

    /**
     * @dev 重写ERC20转账函数，集成所有功能模块
     * @param from 发送方地址
     * @param to 接收方地址
     * @param amount 转账金额
     * 
     * 实现逻辑：
     * 1. 验证交易限制（最大交易额、钱包限额、每日卖出限额等）
     * 2. 计算税费（买入税、卖出税、转账税）
     * 3. 分配税费到税务钱包
     * 4. 自动添加流动性（如果是卖出交易）
     * 5. 执行实际转账
     */
    function _update(address from, address to, uint256 amount) internal virtual override {
        // 验证交易限制，防止恶意交易和机器人攻击
        handlerManager.validateTradeLimits(from, to, amount, balanceOf(to));

        // 计算税费，根据交易类型应用不同税率
        uint256 taxAmount = handlerManager.calculateTax(from, to, amount);
        uint256 transferAmount = amount - taxAmount;

        if (taxAmount > 0) {
            // 分配税费：将税费转移到合约地址并授权处理器管理器使用
            super._update(from, address(this), taxAmount);
            _approve(address(this), address(handlerManager), taxAmount);
            handlerManager.distributeTax(taxAmount);
            
            // 自动添加流动性：如果是卖出交易，部分税费用于流动性
            (bool shouldAddLiquidity, uint256 liquidityAmount) = handlerManager.shouldAutoAddLiquidity(to, taxAmount);
            if (shouldAddLiquidity) {
                handlerManager.autoAddLiquidity(liquidityAmount);
            }
        }

        // 执行实际转账，扣除税费后的净额
        super._update(from, to, transferAmount);
    }

    /**
     * @dev 设置新的处理器管理器地址（仅所有者可调用）
     * @param newManager 新的处理器管理器合约地址
     */
    function setHandlerManager(address newManager) external onlyOwner {
        require(newManager != address(0), "Handler manager cannot be zero address");
        address oldManager = address(handlerManager);
        handlerManager = IHandlerManager(newManager);
        emit HandlerManagerChanged(oldManager, newManager);
    }

    // ========== 配置管理函数 ==========
    // 以下函数将配置管理委托给处理器管理器

    /**
     * @dev 设置税务配置参数
     */
    function setTaxConfig(
        uint256 _buyTax,
        uint256 _sellTax,
        uint256 _transferTax,
        address _taxWallet,
        bool _taxEnabled
    ) external  {
        console.log("setTaxConfig called start:",msg.sender);
        handlerManager.setTaxConfig(_buyTax, _sellTax, _transferTax, _taxWallet, _taxEnabled);
    }

    /**
     * @dev 设置交易限制参数
     */
    function setTradeLimits(
        uint256 _maxTxAmount,
        uint256 _maxWalletAmount,
        uint256 _dailySellLimit,
        bool _limitsEnabled
    ) external onlyOwner {
        handlerManager.setTradeLimits(_maxTxAmount, _maxWalletAmount, _dailySellLimit, _limitsEnabled);
    }

    /**
     * @dev 设置流动性配置参数
     */
    function setLiquidityConfig(
        uint256 _liquidityFee,
        address _liquidityWallet,
        bool _autoLiquidityEnabled,
        uint256 _minTokensForLiquidity
    ) external onlyOwner {
        handlerManager.setLiquidityConfig(_liquidityFee, _liquidityWallet, _autoLiquidityEnabled, _minTokensForLiquidity);
    }

    /**
     * @dev 设置地址的费用排除状态
     */
    function excludeFromFee(address account, bool excluded) external onlyOwner {
        handlerManager.excludeFromFee(account, excluded);
    }

    /**
     * @dev 设置地址的白名单状态
     */
    function setWhitelist(address account, bool whitelisted) external onlyOwner {
        handlerManager.setWhitelist(account, whitelisted);
    }

    /**
     * @dev 设置地址的黑名单状态
     */
    function setBlacklist(address account, bool blacklisted) external onlyOwner {
        handlerManager.setBlacklist(account, blacklisted);
    }

    /**
     * @dev 设置流动性提供者状态
     */
    function setLiquidityProvider(address account, bool isLp) external onlyOwner {
        handlerManager.setLiquidityProvider(account, isLp);
    }

    // ========== 查询函数 ==========
    // 以下函数从处理器管理器获取配置信息

    /**
     * @dev 获取当前税务配置信息
     */
    function getTaxConfig() external view returns (ITaxHandler.TaxInfo memory) {
        return handlerManager.getTaxConfig();
    }

    /**
     * @dev 获取流动性配置信息
     */
    function getLiquidityConfig() external view returns (ITreasuryHandler.LiquidityConfig memory) {
        return handlerManager.getLiquidityConfig();
    }

    /**
     * @dev 获取流动性相关信息
     */
    function getLiquidityInfo() external view returns (ITreasuryHandler.LiquidityInfo memory) {
        return handlerManager.getLiquidityInfo();
    }

    /**
     * @dev 获取交易限制配置信息
     */
    function getTradeLimit() external view returns (ITradingRestric.TradeLimit memory) {
        return handlerManager.getTradeLimit();
    }

    /**
     * @dev 获取账户交易数据（卖出时间、金额、交易次数等）
     */
    function getAccountTradeData(address account) external view returns (
        uint256 lastSellTime,
        uint256 dailySellAmount,
        uint256 dailyTxCount,
        uint256 lastTxTime
    ) {
        return handlerManager.getAccountTradeData(account);
    }

    // ========== 流动性池管理函数 ==========

    /**
     * @dev 手动添加流动性（仅所有者可调用）
     * @param tokenAmount 代币数量
     * @param ethAmount ETH数量
     */
    function addLiquidity(uint256 tokenAmount, uint256 ethAmount) external onlyOwner {
        handlerManager.addLiquidity(tokenAmount, ethAmount);
    }

    /**
     * @dev 手动移除流动性（仅所有者可调用）
     * @param liquidity 流动性代币数量
     */
    function removeLiquidity(uint256 liquidity) external onlyOwner {
        handlerManager.removeLiquidity(liquidity);
    }

    /**
     * @dev 应急函数：提取合约中的ETH和代币（仅所有者可调用）
     * 用于处理意外发送到合约的资金
     */
    function emergencyWithdraw() external onlyOwner {
        payable(owner()).transfer(address(this).balance);
        _transfer(address(this), owner(), balanceOf(address(this)));
    }
    /**
     * @dev 直接铸币函数，跳过处理器检查（仅用于初始化）
     * @param to 接收地址
     * @param amount 铸币数量
     */
    function _mintDirect(address to, uint256 amount) internal {
        // 直接调用父类的_update函数，跳过处理器检查
        super._update(address(0), to, amount);
    }
    
    receive() external payable {}
}
