// SPDX-License-Identifier: MIT
pragma solidity ^0.8;

import {ITaxHandler} from "./ITaxHandler.sol";
import {ITreasuryHandler} from "./ITreasuryHandler.sol";
import {ITradingRestric} from "./ITradingRestric.sol";

/**
 * @title IHandlerManager接口
 * @dev HandlerManager合约的接口定义，定义了所有处理器管理器的功能函数和事件
 */
interface IHandlerManager {
    // ========== 处理器设置函数 ==========

    /**
     * @dev 设置税务处理器
     * @param newHandler 新的税务处理器地址
     */
    function setTaxHandler(address newHandler) external;

    /**
     * @dev 设置资金处理器
     * @param newHandler 新的资金处理器地址
     */
    function setTreasuryHandler(address newHandler) external;

    /**
     * @dev 设置交易限制处理器
     * @param newHandler 新的交易限制处理器地址
     */
    function setTradingRestric(address newHandler) external;

    /**
     * @dev 批量设置处理器
     * @param taxHandlerAddress 税务处理器地址
     * @param treasuryHandlerAddress 资金处理器地址
     * @param tradingRestricAddress 交易限制处理器地址
     */
    function setHandlers(
        address taxHandlerAddress,
        address treasuryHandlerAddress,
        address tradingRestricAddress
    ) external;

    // ========== 配置管理函数 ==========

    /**
     * @dev 设置税务配置参数
     * @param _buyTax 买入税率
     * @param _sellTax 卖出税率
     * @param _transferTax 转账税率
     * @param _taxWallet 税务钱包地址
     * @param _taxEnabled 是否启用税费
     */
    function setTaxConfig(
        uint256 _buyTax,
        uint256 _sellTax,
        uint256 _transferTax,
        address _taxWallet,
        bool _taxEnabled
    ) external;

    /**
     * @dev 设置交易限制参数
     * @param _maxTxAmount 单笔交易最大金额
     * @param _maxWalletAmount 钱包最大持有量
     * @param _dailySellLimit 每日卖出限额
     * @param _limitsEnabled 是否启用限制
     */
    function setTradeLimits(
        uint256 _maxTxAmount,
        uint256 _maxWalletAmount,
        uint256 _dailySellLimit,
        bool _limitsEnabled
    ) external;

    /**
     * @dev 设置流动性配置参数
     * @param _liquidityFee 流动性费用比例
     * @param _liquidityWallet 流动性钱包地址
     * @param _autoLiquidityEnabled 是否启用自动流动性
     * @param _minTokensForLiquidity 最小流动性代币数量
     */
    function setLiquidityConfig(
        uint256 _liquidityFee,
        address _liquidityWallet,
        bool _autoLiquidityEnabled,
        uint256 _minTokensForLiquidity
    ) external;

    /**
     * @dev 设置地址的费用排除状态
     * @param account 要设置的地址
     * @param excluded 是否排除费用
     */
    function excludeFromFee(address account, bool excluded) external;

    /**
     * @dev 设置地址的白名单状态
     * @param account 要设置的地址
     * @param whitelisted 是否加入白名单
     */
    function setWhitelist(address account, bool whitelisted) external;

    /**
     * @dev 设置地址的黑名单状态
     * @param account 要设置的地址
     * @param blacklisted 是否加入黑名单
     */
    function setBlacklist(address account, bool blacklisted) external;

    /**
     * @dev 设置流动性提供者状态
     * @param account 要设置的地址
     * @param isLp 是否为流动性提供者
     */
    function setLiquidityProvider(address account, bool isLp) external;

    // ========== 查询函数 ==========

    /**
     * @dev 获取当前税务配置信息
     * @return TaxInfo 税务配置信息
     */
    function getTaxConfig() external view returns (ITaxHandler.TaxInfo memory);

    /**
     * @dev 获取流动性配置信息
     * @return LiquidityConfig 流动性配置信息
     */
    function getLiquidityConfig() external view returns (ITreasuryHandler.LiquidityConfig memory);

    /**
     * @dev 获取流动性相关信息
     * @return LiquidityInfo 流动性信息
     */
    function getLiquidityInfo() external view returns (ITreasuryHandler.LiquidityInfo memory);

    /**
     * @dev 获取交易限制配置信息
     * @return TradeLimit 交易限制信息
     */
    function getTradeLimit() external view returns (ITradingRestric.TradeLimit memory);

    /**
     * @dev 获取账户交易数据
     * @param account 账户地址
     * @return lastSellTime 最后卖出时间
     * @return dailySellAmount 当日卖出金额
     * @return dailyTxCount 当日交易次数
     * @return lastTxTime 最后交易时间
     */
    function getAccountTradeData(address account) external view returns (
        uint256 lastSellTime,
        uint256 dailySellAmount,
        uint256 dailyTxCount,
        uint256 lastTxTime
    );

    // ========== 核心业务函数 ==========

    /**
     * @dev 计算交易税费
     * @param from 发送方地址
     * @param to 接收方地址
     * @param amount 交易金额
     * @return 计算出的税费金额
     */
    function calculateTax(address from, address to, uint256 amount) external view returns (uint256);

    /**
     * @dev 分配税费
     * @param taxAmount 税费金额
     */
    function distributeTax(uint256 taxAmount) external;

    /**
     * @dev 验证交易限制
     * @param from 发送方地址
     * @param to 接收方地址
     * @param amount 交易金额
     * @param balanceOfTo 接收方余额
     */
    function validateTradeLimits(address from, address to, uint256 amount, uint256 balanceOfTo) external;

    /**
     * @dev 手动添加流动性
     * @param tokenAmount 代币数量
     * @param ethAmount ETH数量
     */
    function addLiquidity(uint256 tokenAmount, uint256 ethAmount) external;

    /**
     * @dev 手动移除流动性
     * @param liquidity 流动性代币数量
     */
    function removeLiquidity(uint256 liquidity) external;

    /**
     * @dev 自动添加流动性
     * @param tokenAmount 代币数量
     */
    function autoAddLiquidity(uint256 tokenAmount) external;

    /**
     * @dev 检查是否应该自动添加流动性
     * @param to 接收方地址
     * @param taxAmount 税费金额
     * @return 是否应该添加流动性
     * @return 流动性金额
     */
    function shouldAutoAddLiquidity(address to, uint256 taxAmount) external view returns (bool, uint256);

    // ========== 状态变量查询 ==========

    /**
     * @dev 获取税务处理器地址
     * @return 税务处理器地址
     */
    function taxHandler() external view returns (ITaxHandler);

    /**
     * @dev 获取资金处理器地址
     * @return 资金处理器地址
     */
    function treasuryHandler() external view returns (ITreasuryHandler);

    /**
     * @dev 获取交易限制处理器地址
     * @return 交易限制处理器地址
     */
    function tradingRestric() external view returns (ITradingRestric);

        // 授权合约管理函数
    function authorizeContract(address _contract) external;
    // 撤销合约授权管理函数
    function revokeContract(address _contract) external;
}
